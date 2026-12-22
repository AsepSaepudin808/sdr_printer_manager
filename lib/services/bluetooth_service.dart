import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'printer_transport.dart';

enum BluetoothConnectionState { disconnected, connecting, connected }

enum PrintOutcome {
  sent,

  /// Printer tidak tersambung; tidak ada data yang dikirim.
  notConnected,

  /// Job lain masih berjalan sampai batas waktu habis; tidak ada data dikirim.
  busy,

  /// Pengiriman terputus di tengah; sebagian data mungkin sudah tercetak,
  /// sehingga job tidak dikirim ulang otomatis.
  interrupted,
}

/// Data yang dikirim sebagai satu kesatuan tanpa disela job lain.
class PrintJob {
  final Uint8List data;
  final Uint8List? before;
  final Duration beforeDelay;
  final Uint8List? after;
  final Duration afterDelay;

  const PrintJob(
    this.data, {
    this.before,
    this.beforeDelay = const Duration(milliseconds: 1500),
    this.after,
    this.afterDelay = const Duration(milliseconds: 1000),
  });
}

/// Pemilik tunggal koneksi printer. Semua operasi berjalan berurutan.
class SdrBluetoothService {
  SdrBluetoothService({
    PrinterTransport transport = const BluetoothPrinterTransport(),
    this.connectTimeout = const Duration(seconds: 12),
    this.probeTimeout = const Duration(seconds: 3),
    this.retryDelay = const Duration(milliseconds: 500),
    this.monitorInterval = const Duration(seconds: 15),
    this.maxMonitorInterval = const Duration(seconds: 60),
  }) : _transport = transport;

  final PrinterTransport _transport;
  final Duration connectTimeout;
  final Duration probeTimeout;
  final Duration retryDelay;
  final Duration monitorInterval;
  final Duration maxMonitorInterval;

  static const Duration _defaultBudget = Duration(seconds: 20);

  final ValueNotifier<BluetoothConnectionState> stateNotifier =
      ValueNotifier(BluetoothConnectionState.disconnected);

  String? _address;
  Future<void> _tail = Future.value();
  int _pending = 0;

  /// Bertambah setiap disconnect agar percobaan sambung lama berhenti.
  int _epoch = 0;
  Timer? _monitor;
  bool _monitoring = false;

  BluetoothConnectionState get state => stateNotifier.value;
  bool get isConnected => state == BluetoothConnectionState.connected;
  String? get lastAddress => _address;

  /// Menetapkan printer tujuan tanpa menunggu tersambung.
  Future<void> setPrinter(String address) async {
    if (_address == address) return;
    _address = address;
    await disconnect();
  }

  Future<bool> connect(String address,
      {Duration budget = _defaultBudget}) async {
    await setPrinter(address);
    return _exclusive(() => _ensureConnected(budget));
  }

  Future<void> disconnect() async {
    _epoch++;
    await _transport.abort();
    stateNotifier.value = BluetoothConnectionState.disconnected;
  }

  Future<bool> checkConnection() => _exclusive(_probe);

  Future<bool> sendRaw(Uint8List data) async =>
      await send(PrintJob(data)) == PrintOutcome.sent;

  /// Mengirim [job]. Bila [budget] habis sebelum pengiriman dimulai, job
  /// dibatalkan dan dijamin tidak tercetak belakangan.
  Future<PrintOutcome> send(PrintJob job, {Duration budget = _defaultBudget}) {
    final result = Completer<PrintOutcome>();
    final elapsed = clock.stopwatch()..start();
    var started = false;
    var cancelled = false;

    final waitLimit = Timer(budget, () {
      if (started) return;
      cancelled = true;
      result.complete(
          isConnected ? PrintOutcome.busy : PrintOutcome.notConnected);
    });

    unawaited(_exclusive(() async {
      if (cancelled) return;
      started = true;
      waitLimit.cancel();
      try {
        final reserved = job.before == null ? Duration.zero : job.beforeDelay;
        if (!await _ensureConnected(budget - elapsed.elapsed - reserved)) {
          result.complete(PrintOutcome.notConnected);
          return;
        }
        if (job.before != null) {
          if (!await _write(job.before!)) {
            result.complete(PrintOutcome.interrupted);
            return;
          }
          await Future<void>.delayed(job.beforeDelay);
        }
        final ok = await _write(job.data);
        result.complete(ok ? PrintOutcome.sent : PrintOutcome.interrupted);
        if (ok && job.after != null) {
          await Future<void>.delayed(job.afterDelay);
          await _write(job.after!);
        }
      } catch (e) {
        debugPrint('[SDR-BT] send error: $e');
        if (!result.isCompleted) result.complete(PrintOutcome.interrupted);
      }
    }));
    return result.future;
  }

  /// Menjaga printer tetap tersambung selama server aktif.
  void startMonitor() {
    _monitoring = true;
    _scheduleMonitor(monitorInterval);
  }

  void stopMonitor() {
    _monitoring = false;
    _monitor?.cancel();
  }

  void _scheduleMonitor(Duration interval) {
    _monitor?.cancel();
    _monitor = Timer(interval, () async {
      final ok = _pending > 0 || await _exclusive(_monitorTick);
      if (!_monitoring) return;
      final next = ok ? monitorInterval : interval * 2;
      _scheduleMonitor(next > maxMonitorInterval ? maxMonitorInterval : next);
    });
  }

  Future<bool> _monitorTick() async {
    if (_address == null) return true;
    if (await _transport.isConnected()) {
      stateNotifier.value = BluetoothConnectionState.connected;
      return true;
    }
    stateNotifier.value = BluetoothConnectionState.disconnected;
    if (!await _transport.isEnabled()) return false;
    return _connectOnce(connectTimeout);
  }

  Future<bool> _ensureConnected(Duration budget) async {
    if (_address == null) return false;
    if (await _transport.isConnected() && await _probe()) return true;

    final elapsed = clock.stopwatch()..start();
    final epoch = _epoch;
    while (epoch == _epoch) {
      final remaining = budget - elapsed.elapsed;
      if (remaining <= Duration.zero) return false;
      if (!await _transport.isEnabled()) {
        stateNotifier.value = BluetoothConnectionState.disconnected;
        return false;
      }
      if (await _connectOnce(
          remaining < connectTimeout ? remaining : connectTimeout)) {
        return true;
      }
      if (budget - elapsed.elapsed <= retryDelay) return false;
      await Future<void>.delayed(retryDelay);
    }
    return false;
  }

  Future<bool> _connectOnce(Duration timeout) async {
    final address = _address;
    if (address == null) return false;
    stateNotifier.value = BluetoothConnectionState.connecting;
    final ok = await _guard(() => _transport.connect(address), timeout);
    // Printer bisa diganti selagi connect berjalan.
    final valid = ok && address == _address;
    if (ok && !valid) await _transport.abort();
    stateNotifier.value = valid
        ? BluetoothConnectionState.connected
        : BluetoothConnectionState.disconnected;
    return valid;
  }

  Future<bool> _probe() async {
    final ok = await _guard(_transport.probe, probeTimeout);
    stateNotifier.value = ok
        ? BluetoothConnectionState.connected
        : BluetoothConnectionState.disconnected;
    return ok;
  }

  Future<bool> _write(Uint8List data) async {
    final timeout = Duration(seconds: 15 + data.length ~/ 4096);
    final ok = await _guard(() => _transport.write(data), timeout);
    if (!ok) stateNotifier.value = BluetoothConnectionState.disconnected;
    return ok;
  }

  /// Batas waktu yang benar-benar menghentikan operasi native, bukan sekadar
  /// berhenti menunggu.
  Future<bool> _guard(Future<bool> Function() action, Duration timeout) async {
    try {
      return await action().timeout(timeout);
    } on TimeoutException {
      await _transport.abort();
      return false;
    } catch (e) {
      debugPrint('[SDR-BT] transport error: $e');
      return false;
    }
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    _pending++;
    final run = _tail.then((_) => action()).whenComplete(() => _pending--);
    _tail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}
