import 'package:flutter_test/flutter_test.dart';
import 'package:sdr_printer_manager/services/background_monitor.dart';

void main() {
  late Duration now;
  late BackgroundMonitor monitor;

  setUp(() {
    now = Duration.zero;
    monitor = BackgroundMonitor(clock: () => now);
  });

  test('detak teratur selama satu menit dinyatakan lulus', () {
    monitor.onPaused();
    for (var i = 0; i < 31; i++) {
      now += const Duration(seconds: 2);
      monitor.recordTick();
    }
    final report = monitor.onResumed()!;
    expect(report.frozen, isFalse);
    expect(report.duration.inSeconds, 62);
  });

  test('jeda panjang tanpa detak dinyatakan beku', () {
    monitor.onPaused();
    now += const Duration(seconds: 30);
    final report = monitor.onResumed()!;
    expect(report.frozen, isTrue);
    expect(report.longestGap.inSeconds, 30);
  });

  test('durasi singkat tidak menghasilkan kesimpulan', () {
    monitor.onPaused();
    now += const Duration(seconds: 5);
    expect(monitor.onResumed(), isNull);
    expect(monitor.lastReport, isNull);
  });
}
