import 'dart:async';
import 'dart:typed_data';

import 'package:sdr_printer_manager/services/printer_transport.dart';

/// Printer tiruan yang mencatat urutan operasi.
class FakeTransport implements PrinterTransport {
  bool printerOn = true;
  bool connected = false;
  bool writeOk = true;
  Duration connectTime = Duration.zero;
  Duration writeTime = Duration.zero;

  /// Bila true, write tertahan sampai abort dipanggil (mis. kertas habis).
  bool writeHangs = false;

  int connectCalls = 0;
  int aborts = 0;
  int activeWrites = 0;
  int maxActiveWrites = 0;
  final List<Uint8List> written = [];
  Completer<bool>? _stuck;

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<bool> connect(String address) async {
    connectCalls++;
    await Future<void>.delayed(connectTime);
    return connected = printerOn;
  }

  @override
  Future<bool> isConnected() async => connected;

  @override
  Future<bool> probe() async => connected = connected && printerOn;

  @override
  Future<bool> write(Uint8List bytes) async {
    activeWrites++;
    if (activeWrites > maxActiveWrites) maxActiveWrites = activeWrites;
    try {
      if (writeHangs) return await (_stuck = Completer<bool>()).future;
      await Future<void>.delayed(writeTime);
      if (!writeOk) return connected = false;
      written.add(bytes);
      return true;
    } finally {
      activeWrites--;
    }
  }

  @override
  Future<void> abort() async {
    aborts++;
    connected = false;
    if (_stuck?.isCompleted == false) _stuck!.complete(false);
  }
}
