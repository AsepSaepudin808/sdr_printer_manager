import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdr_printer_manager/main.dart';
import 'package:sdr_printer_manager/utils/constants.dart';

void main() {
  testWidgets('splash menampilkan versi aplikasi', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SdrPrinterApp()));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('V${AppConstants.appVersion}'), findsOneWidget);
  });
}
