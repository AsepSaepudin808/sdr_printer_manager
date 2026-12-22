import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdr_printer_manager/utils/constants.dart';

void main() {
  test('AppConstants.appVersion sama dengan pubspec.yaml', () {
    final version = RegExp(r'^version: ([\d.]+)\+(\d+)$', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync());

    expect(version, isNotNull, reason: 'version wajib memuat +versionCode');
    expect(AppConstants.appVersion, version!.group(1));
  });
}
