import 'dart:async';

/// Mengukur apakah aplikasi tetap berjalan saat berada di latar belakang.
///
/// Memakai jam monotonik: waktu tidur perangkat tidak dihitung, sedangkan
/// pembekuan proses oleh penghemat baterai terlihat sebagai jeda antar detak.
class BackgroundMonitor {
  BackgroundMonitor({
    this.tick = const Duration(seconds: 2),
    this.freezeThreshold = const Duration(seconds: 10),
    this.minimumTest = const Duration(seconds: 60),
    Duration Function()? clock,
  }) : _clock = clock ?? _monotonic;

  static final Stopwatch _stopwatch = Stopwatch()..start();
  static Duration _monotonic() => _stopwatch.elapsed;

  final Duration tick;
  final Duration freezeThreshold;
  final Duration minimumTest;
  final Duration Function() _clock;

  Timer? _timer;
  Duration _startedAt = Duration.zero;
  Duration _lastTick = Duration.zero;
  Duration _longestGap = Duration.zero;

  BackgroundReport? lastReport;

  void onPaused() {
    _timer?.cancel();
    _startedAt = _lastTick = _clock();
    _longestGap = Duration.zero;
    _timer = Timer.periodic(tick, (_) => recordTick());
  }

  void recordTick() {
    final now = _clock();
    final gap = now - _lastTick;
    if (gap > _longestGap) _longestGap = gap;
    _lastTick = now;
  }

  /// Mengembalikan laporan, atau null bila durasinya terlalu singkat untuk
  /// menyimpulkan apa pun.
  BackgroundReport? onResumed() {
    if (_timer == null) return null;
    _timer!.cancel();
    _timer = null;
    recordTick();
    final duration = _clock() - _startedAt;
    final frozen = _longestGap >= freezeThreshold;
    if (!frozen && duration < minimumTest) return null;
    return lastReport = BackgroundReport(
        duration: duration, longestGap: _longestGap, frozen: frozen);
  }
}

class BackgroundReport {
  final Duration duration;
  final Duration longestGap;
  final bool frozen;

  const BackgroundReport({
    required this.duration,
    required this.longestGap,
    required this.frozen,
  });
}

final backgroundMonitor = BackgroundMonitor();
