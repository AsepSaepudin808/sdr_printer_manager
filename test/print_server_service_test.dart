import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdr_printer_manager/services/bluetooth_service.dart';
import 'package:sdr_printer_manager/services/print_server_service.dart';
import 'package:sdr_printer_manager/utils/constants.dart';
import 'package:sdr_printer_manager/utils/escpos/escpos_config.dart';
import 'package:sdr_printer_manager/utils/escpos/escpos_receipts.dart';

import 'fake_transport.dart';

void main() {
  late FakeTransport transport;
  late SdrBluetoothService bluetooth;
  late PrintServerService server;
  late EscPosConfig config;

  setUp(() async {
    transport = FakeTransport();
    bluetooth = SdrBluetoothService(transport: transport);
    await bluetooth.setPrinter('00:11:22:33:44:55');
    config = const EscPosConfig();
    server = PrintServerService();
    await server.start(
      port: 0,
      formatter: () => EscPosFormatter(config),
      bluetoothService: bluetooth,
    );
  });

  tearDown(() => server.stop());

  Future<(int, Map<String, dynamic>)> call(String method, String path,
      [Object? body]) async {
    final client = HttpClient();
    try {
      final request =
          await client.open(method, '127.0.0.1', server.port!, path);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(body is String ? body : jsonEncode(body));
      }
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return (
        response.statusCode,
        text.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(text) as Map<String, dynamic>
      );
    } finally {
      client.close(force: true);
    }
  }

  final order = {
    'format': 'odoo_json',
    'data': {
      'name': 'POS/2026/00123',
      'date': '2026-12-21T12:28:00Z',
      'cashier': 'Kasir',
      'company': {'name': 'Toko'},
      'orderlines': [
        {'product_name': 'Tahu', 'qty': 1, 'price': 20000}
      ],
      'paymentlines': [
        {'name': 'Cash', 'amount': 20000}
      ],
      'total_with_tax': 20000,
    },
  };

  test('/status melaporkan versi dan status printer', () async {
    final (code, body) = await call('GET', '/status');
    expect(code, 200);
    expect(body['version'], AppConstants.appVersion);
    expect(body['printer_connected'], isFalse);
  });

  test('/print mencetak struk walau printer belum tersambung', () async {
    final (code, body) = await call('POST', '/print', order);
    expect(code, 200);
    expect(body['status'], 'ok');
    expect(transport.written, hasLength(1));
  });

  test('printer mati dijawab 503 sebelum timeout POS', () async {
    transport.printerOn = false;
    final clock = Stopwatch()..start();
    final (code, body) = await call('POST', '/print', order);
    expect(code, 503);
    expect(body['code'], 'printer_offline');
    expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('payload rusak dijawab 400 tanpa membocorkan exception', () async {
    final (code, body) = await call('POST', '/print', '{rusak');
    expect(code, 400);
    expect(body['message'], isNot(contains('Exception')));
    expect(transport.written, isEmpty);
  });

  test('pengaturan formatter baru berlaku tanpa menyalakan ulang server',
      () async {
    await call('POST', '/print', {'format': 'text', 'data': 'A'});
    config = const EscPosConfig(autoCut: true);
    await call('POST', '/print', {'format': 'text', 'data': 'A'});
    expect(transport.written[1], isNot(transport.written[0]));
  });

  test('laci dibuka sesudah struk sesuai pengaturan', () async {
    server.setCashDrawerMode(CashDrawerMode.openAfterPrint);
    final (code, _) = await call('POST', '/print', order);
    expect(code, 200);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(transport.written, hasLength(2));
  });

  test('QRIS dapat dimatikan', () async {
    server.setPrintQris(false);
    final (code, _) = await call('POST', '/print-qris', {'amount': 1000});
    expect(code, 200);
    expect(transport.written, isEmpty);
  });

  test('data base64 diteruskan apa adanya', () async {
    final raw = Uint8List.fromList([27, 64, 65]);
    await call(
        'POST', '/print', {'format': 'escpos', 'data': base64Encode(raw)});
    expect(transport.written.single, raw);
  });
}
