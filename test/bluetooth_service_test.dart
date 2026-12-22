import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdr_printer_manager/services/bluetooth_service.dart';

import 'fake_transport.dart';

const _mac = '00:11:22:33:44:55';
Uint8List _bytes(int v) => Uint8List.fromList([v]);

void main() {
  late FakeTransport transport;
  late SdrBluetoothService service;

  // Service dibuat di dalam zona waktu tiruan agar antreannya ikut dikendalikan.
  void simulate(void Function(FakeAsync async) body) => fakeAsync((async) {
        transport = FakeTransport();
        service = SdrBluetoothService(transport: transport);
        body(async);
      });

  T run<T>(FakeAsync async, Future<T> future, Duration elapse) {
    late T value;
    var done = false;
    future.then((v) {
      value = v;
      done = true;
    });
    async.elapse(elapse);
    expect(done, isTrue, reason: 'belum selesai setelah $elapse');
    return value;
  }

  test('job menyambungkan printer sendiri bila belum tersambung', () {
    simulate((async) {
      service.setPrinter(_mac);
      final outcome = run(
          async, service.send(PrintJob(_bytes(1))), const Duration(seconds: 1));
      expect(outcome, PrintOutcome.sent);
      expect(service.isConnected, isTrue);
    });
  });

  test('printer mati: gagal dalam batas waktu dan tidak tercetak belakangan',
      () {
    simulate((async) {
      transport
        ..printerOn = false
        ..connectTime = const Duration(seconds: 8);
      service.setPrinter(_mac);
      final outcome = run(
          async,
          service.send(PrintJob(_bytes(1)), budget: const Duration(seconds: 4)),
          const Duration(milliseconds: 4100));
      expect(outcome, PrintOutcome.notConnected);

      transport.printerOn = true;
      async.elapse(const Duration(minutes: 1));
      expect(transport.written, isEmpty);
    });
  });

  test('job yang kehabisan waktu di antrean dibatalkan', () {
    simulate((async) {
      transport.writeTime = const Duration(seconds: 10);
      service.setPrinter(_mac);
      service.send(PrintJob(_bytes(1)));
      final second = run(
          async,
          service.send(PrintJob(_bytes(2)), budget: const Duration(seconds: 4)),
          const Duration(seconds: 5));
      expect(second, PrintOutcome.busy);
      async.elapse(const Duration(minutes: 1));
      expect(transport.written, [_bytes(1)]);
    });
  });

  test('job bersamaan dikirim satu per satu dan laci tidak menyela', () {
    simulate((async) {
      transport.writeTime = const Duration(milliseconds: 100);
      service.setPrinter(_mac);
      service.send(PrintJob(_bytes(1), after: _bytes(9)));
      service.send(PrintJob(_bytes(2)));
      async.elapse(const Duration(seconds: 5));
      expect(transport.written, [_bytes(1), _bytes(9), _bytes(2)]);
      expect(transport.maxActiveWrites, 1);
    });
  });

  test('pengiriman terputus tidak dikirim ulang', () {
    simulate((async) {
      transport.writeOk = false;
      service.setPrinter(_mac);
      final outcome = run(
          async, service.send(PrintJob(_bytes(1))), const Duration(seconds: 1));
      expect(outcome, PrintOutcome.interrupted);
      transport.writeOk = true;
      async.elapse(const Duration(minutes: 1));
      expect(transport.written, isEmpty);
    });
  });

  test('write yang tertahan dihentikan sehingga job berikutnya jalan', () {
    simulate((async) {
      transport.writeHangs = true;
      service.setPrinter(_mac);
      final first = run(async, service.send(PrintJob(_bytes(1))),
          const Duration(seconds: 16));
      expect(first, PrintOutcome.interrupted);

      transport.writeHangs = false;
      final second = run(
          async, service.send(PrintJob(_bytes(2))), const Duration(seconds: 1));
      expect(second, PrintOutcome.sent);
    });
  });

  test('monitor menyambung ulang setelah printer menyala lagi', () {
    simulate((async) {
      transport.printerOn = false;
      service.setPrinter(_mac);
      service.startMonitor();
      async.elapse(const Duration(minutes: 2));
      expect(service.isConnected, isFalse);

      transport.printerOn = true;
      async.elapse(const Duration(seconds: 61));
      expect(service.isConnected, isTrue);
      expect(transport.written, isEmpty);
      service.stopMonitor();
    });
  });

  test('disconnect menghentikan percobaan sambung yang berulang', () {
    simulate((async) {
      transport.printerOn = false;
      service.connect(_mac);
      async.elapse(const Duration(seconds: 1));
      service.disconnect();
      async.elapse(const Duration(seconds: 1));
      final calls = transport.connectCalls;
      async.elapse(const Duration(seconds: 30));
      expect(transport.connectCalls, calls);
    });
  });
}
