import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import '../utils/constants.dart';
import '../utils/escpos/escpos_commands.dart';
import '../utils/escpos/escpos_config.dart';
import '../utils/escpos/escpos_receipts.dart';
import '../utils/test_print_template.dart';
import 'bluetooth_service.dart';

class PrintServerService {
  /// Lebih pendek dari timeout bawaan POS (5 detik), sehingga POS menerima
  /// jawaban pasti dan job yang gagal tidak tercetak belakangan.
  static const Duration jobBudget = Duration(seconds: 4);

  HttpServer? _server;
  SdrBluetoothService? _btService;
  EscPosFormatter Function()? _formatterBuilder;

  Function(String)? onLog;
  Function()? onPrintSuccess;
  Function(bool)? onStatusChange;
  Function(String type, String label, bool success, int dataSize)? onPrintJob;

  PaperSize _paperSize = PaperSize.mm58;
  CashDrawerMode _cashDrawerMode = CashDrawerMode.off;
  bool _sessionSummaryCashDrawer = false;
  bool _printQris = true;

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  /// Dibaca setiap job agar perubahan pengaturan langsung berlaku.
  EscPosFormatter get _formatter => _formatterBuilder!();

  void setPaperSize(PaperSize size) => _paperSize = size;
  void setCashDrawerMode(CashDrawerMode mode) => _cashDrawerMode = mode;
  void setSessionSummaryCashDrawer(bool value) =>
      _sessionSummaryCashDrawer = value;
  void setPrintQris(bool value) => _printQris = value;

  static Response _json(int status, String state, String message,
          [Map<String, Object?> extra = const {}]) =>
      Response(status,
          body: jsonEncode({'status': state, 'message': message, ...extra}),
          headers: const {
            'Content-Type': 'application/json',
            'Access-Control-Allow-Origin': '*',
          });

  static Response _preflight(String methods, String headers) =>
      Response.ok('', headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': methods,
        'Access-Control-Allow-Headers': headers,
        'Access-Control-Allow-Private-Network': 'true',
      });

  Future<Response> _send(PrintJob job, String type, String label) async {
    final size = job.data.length;
    final outcome = await _btService!.send(job, budget: jobBudget);
    final ok = outcome == PrintOutcome.sent;
    onPrintJob?.call(type, label, ok, size);
    if (ok) {
      onLog?.call('✅ Print berhasil (${size}B dikirim)');
      onPrintSuccess?.call();
      return _json(200, 'ok', 'Print berhasil');
    }
    final (code, message) = switch (outcome) {
      PrintOutcome.busy => ('printer_busy', 'Printer sedang mencetak job lain'),
      PrintOutcome.interrupted => (
          'print_interrupted',
          'Koneksi terputus saat mencetak. Periksa struk sebelum mencetak ulang'
        ),
      _ => (
          'printer_offline',
          'Printer tidak tersambung. Pastikan printer menyala'
        ),
    };
    onLog?.call('❌ $message');
    return _json(503, 'error', message, {'code': code});
  }

  Future<Response> _handle(
      String path, Future<Response> Function() action) async {
    try {
      return await action();
    } on FormatException catch (e) {
      onLog?.call('❌ Data $path tidak valid');
      debugPrint('[SDR] $path format error: $e');
      return _json(
          400, 'error', 'Format data tidak valid', {'code': 'invalid_payload'});
    } catch (e, st) {
      onLog?.call('❌ Gagal memproses $path');
      debugPrint('[SDR] $path error:\n$e\n$st');
      return _json(500, 'error', 'Gagal memproses data cetak',
          {'code': 'internal_error'});
    }
  }

  static Map<String, dynamic> _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is String) return _asMap(jsonDecode(value));
    throw const FormatException('Objek JSON diharapkan');
  }

  static String _firstText(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key]?.toString() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  Future<Response> _testPrint(Request req) => _handle('/test-print', () {
        final type = req.url.queryParameters['type'] == 'test_long'
            ? 'test_long'
            : 'test_short';
        final data = type == 'test_long'
            ? TestPrintTemplate.buildTestLong(_paperSize, _formatter)
            : TestPrintTemplate.buildTestShort(_paperSize, _formatter);
        return _send(PrintJob(data), 'test', 'Test Print ($type)');
      });

  Future<Response> _qris(Request req) => _handle('/print-qris', () async {
        if (!_printQris) {
          onLog?.call('Cetak QRIS dimatikan di pengaturan');
          return _json(200, 'ok', 'QRIS print disabled');
        }
        onLog?.call('📥 Request print QRIS dari Odoo!');
        final json = _asMap(await req.readAsString());
        final data = json['data'] is Map<String, dynamic>
            ? json['data'] as Map<String, dynamic>
            : json;
        return _send(PrintJob(_formatter.buildQRISReceipt(data, _paperSize)),
            'qris', 'QRIS Receipt');
      });

  Future<Response> _print(Request req) => _handle('/print', () async {
        onLog?.call('📥 Request masuk dari Odoo!');
        final contentType = req.headers['content-type'] ?? '';

        if (contentType.contains('text/plain')) {
          return _printText(await req.readAsString());
        }
        if (!contentType.contains('application/json')) {
          final bytes = await req.read().expand((x) => x).toList();
          return _send(
              PrintJob(Uint8List.fromList(bytes)), 'escpos', 'Binary Data');
        }

        final json = _asMap(await req.readAsString());
        final data = json['data'];
        switch (json['format'] as String? ?? 'escpos') {
          case 'session_summary':
            return _printSessionSummary(_asMap(data));
          case 'odoo_json':
            return _printReceipt(_asMap(data));
          case 'text':
            return _printText(data is String ? data : data.toString());
          default:
            if (data is! String || data.isEmpty) {
              throw const FormatException('Data base64 kosong');
            }
            return _send(
                PrintJob(base64Decode(data)), 'escpos', 'ESC/POS Data');
        }
      });

  Future<Response> _printText(String text) => _send(
      PrintJob(_formatter.textToEscPos(text, _paperSize)),
      'text',
      'Cetak Teks');

  Future<Response> _printSessionSummary(Map<String, dynamic> data) {
    final name = _firstText(data, ['session_name', 'name', 'session_id']);
    return _send(
      PrintJob(
        _formatter.buildSessionSummary(data, _paperSize),
        after:
            _sessionSummaryCashDrawer ? EscPosCommands.openCashDrawer() : null,
      ),
      'session_summary',
      name.isEmpty ? 'Session Summary Report' : 'Session Summary $name',
    );
  }

  Future<Response> _printReceipt(Map<String, dynamic> data) {
    final basic = data['receipt_type'] == 'basic';
    final name = _firstText(data, ['name', 'order_ref', 'pos_reference']);
    final title = basic ? 'Basic Receipt' : 'Full Receipt';
    return _send(
      PrintJob(
        _formatter.buildFromOdooData(data, _paperSize, basic: basic),
        before: _cashDrawerMode == CashDrawerMode.openBeforePrint
            ? EscPosCommands.openCashDrawer()
            : null,
        after: _cashDrawerMode == CashDrawerMode.openAfterPrint
            ? EscPosCommands.openCashDrawer()
            : null,
      ),
      basic ? 'receipt_basic' : 'receipt_full',
      name.isEmpty ? title : '$title\n$name',
    );
  }

  Handler _buildHandler() {
    final router = Router()
      ..get(
          '/status',
          (Request req) => _json(200, 'ok', 'Server aktif', {
                'server': 'dPrinter Mart',
                'version': AppConstants.appVersion,
                'printer_connected': _btService?.isConnected ?? false,
              }))
      ..get('/test-print', _testPrint)
      ..post('/print', _print)
      ..post('/print-qris', _qris)
      ..options('/status',
          (Request req) => _preflight('GET, OPTIONS', 'Content-Type'));
    for (final path in ['/print', '/print-qris']) {
      router.options(
          path,
          (Request req) => _preflight(
              'POST, OPTIONS', 'Content-Type, X-Print-Format, X-Print-Source'));
    }
    return router.call;
  }

  Future<void> start({
    required int port,
    required EscPosFormatter Function() formatter,
    required SdrBluetoothService bluetoothService,
    PaperSize paperSize = PaperSize.mm58,
  }) async {
    _btService = bluetoothService;
    _formatterBuilder = formatter;
    _paperSize = paperSize;

    try {
      if (_server != null) {
        await _server?.close(force: true);
        _server = null;
      }
      _server = await io.serve(
          _buildHandler(), InternetAddress.loopbackIPv4, port,
          shared: true);
      onStatusChange?.call(true);
      onLog?.call('🚀 HTTP Server aktif di port $port (localhost only)');
    } catch (e) {
      onLog?.call('❌ Gagal memulai server: $e');
      onStatusChange?.call(false);
      rethrow;
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    onStatusChange?.call(false);
    onLog?.call('⏹️ HTTP Server dihentikan');
  }
}
