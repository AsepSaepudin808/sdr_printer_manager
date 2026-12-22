import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../providers/app_state_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../services/background_monitor.dart';
import '../services/bluetooth_scan_helper.dart';
import '../services/foreground_service_helper.dart';
import '../services/bluetooth_settings_helper.dart';
import '../utils/strings.dart';

enum _StepStatus { pending, checking, ok, fail }

class _DiagStep {
  final String title;
  final String description;
  final IconData icon;
  String? actionLabel;
  VoidCallback? onAction;

  _DiagStep({
    required this.title,
    required this.description,
    required this.icon,
    this.actionLabel,
    this.onAction,
  });
}

class ConnectionTroubleshootScreen extends ConsumerStatefulWidget {
  const ConnectionTroubleshootScreen({super.key});

  @override
  ConsumerState<ConnectionTroubleshootScreen> createState() =>
      _ConnectionTroubleshootScreenState();
}

class _ConnectionTroubleshootScreenState
    extends ConsumerState<ConnectionTroubleshootScreen> {
  List<_DiagStep> _steps = const [];
  // Dipisah dari _steps karena daftar langkah dibuat ulang setiap build.
  final List<_StepStatus> _statuses = List.filled(7, _StepStatus.pending);
  bool _running = false;

  List<_DiagStep> _buildSteps() {
    return [
      _DiagStep(
        title: S.troubleshootBluetoothOnTitle,
        description: S.troubleshootBluetoothOnDesc,
        icon: Icons.bluetooth_rounded,
        actionLabel: S.troubleshootBluetoothOnAction,
        onAction: () => BluetoothSettingsHelper.openBluetoothSettings(),
      ),
      _DiagStep(
        title: S.troubleshootPermissionsTitle,
        description: S.troubleshootPermissionsDesc,
        icon: Icons.lock_outline_rounded,
        actionLabel: S.troubleshootPermissionsAction,
        onAction: () async {
          await Permission.bluetoothConnect.request();
          await Permission.locationWhenInUse.request();
          await _runCheck(1);
        },
      ),
      _DiagStep(
        title: S.troubleshootPrinterPairedTitle,
        description: S.troubleshootPrinterPairedDesc,
        icon: Icons.print_rounded,
        actionLabel: S.troubleshootPrinterPairedAction,
        onAction: () => _runCheck(2),
      ),
      _DiagStep(
        title: S.troubleshootConnectionTitle,
        description: S.troubleshootConnectionDesc,
        icon: Icons.wifi_rounded,
        actionLabel: S.troubleshootConnectionAction,
        onAction: () => _runCheck(3),
      ),
      _DiagStep(
        title: S.troubleshootServerTitle,
        description: S.troubleshootServerDesc,
        icon: Icons.dns_rounded,
        actionLabel: S.troubleshootCheck,
        onAction: () => _runCheck(4),
      ),
      _DiagStep(
        title: S.troubleshootBatteryTitle,
        description: S.troubleshootBatteryDesc,
        icon: Icons.battery_saver_rounded,
        actionLabel: S.troubleshootAllow,
        onAction: () async {
          await ForegroundServiceHelper.requestIgnoreBatteryOptimizations();
          await _runCheck(5);
        },
      ),
      _DiagStep(
        title: S.troubleshootBackgroundTitle,
        description: _backgroundDescription(),
        icon: Icons.nights_stay_rounded,
        actionLabel: S.troubleshootCheck,
        onAction: () => _runCheck(6),
      ),
    ];
  }

  String _backgroundDescription() {
    final report = backgroundMonitor.lastReport;
    if (report == null) return S.troubleshootBackgroundNotTested;
    return report.frozen
        ? S.appFrozen(report.longestGap.inSeconds)
        : S.troubleshootBackgroundOk(report.duration.inSeconds);
  }

  Future<bool> _serverResponds() async {
    final port = ref.read(serverStateProvider).port;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await client.get('127.0.0.1', port, '/status');
      final response =
          await request.close().timeout(const Duration(seconds: 3));
      final body = await response.transform(utf8.decoder).join();
      return (jsonDecode(body) as Map)['server'] == 'dPrinter Mart';
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _runCheck(int index) async {
    if (!mounted) return;
    setState(() => _statuses[index] = _StepStatus.checking);
    final result = await _check(index);
    if (!mounted) return;
    setState(() => _statuses[index] = result);
  }

  Future<_StepStatus> _check(int index) async {
    switch (index) {
      case 0:
        return await BluetoothScanHelper.isBluetoothEnabled()
            ? _StepStatus.ok
            : _StepStatus.fail;
      case 1:
        final bt = await Permission.bluetoothConnect.status;
        final loc = await Permission.locationWhenInUse.status;
        return (bt.isGranted && loc.isGranted) ? _StepStatus.ok : _StepStatus.fail;
      case 2:
        final config = ref.read(printerConfigProvider);
        final printer = config.printer;
        if (printer == null) return _StepStatus.fail;
        final devices = await BluetoothScanHelper.getPairedDevices();
        return devices.any((d) =>
                d.mac.toUpperCase() == printer.address.toUpperCase())
            ? _StepStatus.ok
            : _StepStatus.fail;
      case 3:
        final config = ref.read(printerConfigProvider);
        final printer = config.printer;
        if (printer == null) return _StepStatus.fail;
        final bt = ref.read(bluetoothServiceProvider);
        final connected = await bt.connect(printer.address);
        return connected ? _StepStatus.ok : _StepStatus.fail;
      case 4:
        return await _serverResponds() ? _StepStatus.ok : _StepStatus.fail;
      case 5:
        return await ForegroundServiceHelper.isIgnoringBatteryOptimizations()
            ? _StepStatus.ok
            : _StepStatus.fail;
      case 6:
        final report = backgroundMonitor.lastReport;
        if (report == null) return _StepStatus.pending;
        return report.frozen ? _StepStatus.fail : _StepStatus.ok;
    }
    return _StepStatus.fail;
  }

  Future<void> _runAll() async {
    if (_running) return;
    setState(() => _running = true);
    for (var i = 0; i < _steps.length; i++) {
      if (!mounted) break;
      await _runCheck(i);
    }
    if (!mounted) return;
    setState(() => _running = false);
    final allOk = _statuses.every((s) => s == _StepStatus.ok);
    if (allOk) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(S.troubleshootAllPassed),
        backgroundColor: const Color(0xFF06C270),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langProvider);
    _steps = _buildSteps();
    return Scaffold(
      appBar: AppBar(
        title: Text(S.troubleshootTitle, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(children: [
              Icon(Icons.info_outline_rounded,
                  color: Colors.blue.shade700, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  S.troubleshootIntro,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          ...List.generate(_steps.length, (i) => _buildStepCard(i)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _running ? null : _runAll,
              icon: _running
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(
                S.runAllChecks,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2BBCC4),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepCard(int index) {
    final step = _steps[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          _statusIcon(_statuses[index]),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14)),
                const SizedBox(height: 2),
                Text(step.description,
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
          ),
          if (step.actionLabel != null)
            TextButton(
              onPressed: () {
                if (_statuses[index] == _StepStatus.checking) return;
                step.onAction?.call();
              },
              child: Text(step.actionLabel!,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]),
      ),
    );
  }

  Widget _statusIcon(_StepStatus status) {
    final map = {
      _StepStatus.pending: (Icons.circle_outlined, Colors.grey.shade400),
      _StepStatus.checking:
          (Icons.hourglass_top_rounded, Colors.orange.shade600),
      _StepStatus.ok: (Icons.check_circle_rounded, const Color(0xFF06C270)),
      _StepStatus.fail: (Icons.error_rounded, const Color(0xFFFF3B30)),
    };
    final (icon, color) = map[status]!;
    if (status == _StepStatus.checking) {
      return SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
            strokeWidth: 2.5, color: color),
      );
    }
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}