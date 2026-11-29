import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/widgets/custom_button.dart';
import 'package:sixam_mart/theme/light_theme.dart';

void main() {
  setUp(() => Get.testMode = true);
  tearDown(() => Get.reset());

  test('Customer root does not override inherited system text scaling', () {
    final source = File('lib/main.dart').readAsStringSync();
    final rootBuilder = source.substring(
      source.indexOf('Widget build(BuildContext context)'),
    );

    // The widget checks below exercise the shared visible control. This source
    // guard separately covers the real app root without booting Firebase,
    // deep-link plugins, network-backed controllers, or the splash router.
    expect(
      rootBuilder,
      isNot(
        matches(
          RegExp(
            r'\b(?:textScaler|textScaleFactor)\s*:|'
            r'\bMediaQuery\.(?:withNoTextScaling|withClampedTextScaling)\s*\(',
          ),
        ),
      ),
      reason: 'Customer must inherit platform text size like Vendor/Courier.',
    );
  });

  for (final scale in [0.8, 1.0, 1.5]) {
    testWidgets('iOS Customer button inherits system text size $scale', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _pumpCustomerControl(tester);

      _expectControlScale(tester, scale);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Customer button reacts to a live system text-size change', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpCustomerControl(tester);
    _expectControlScale(tester, 1);

    tester.platformDispatcher.textScaleFactorTestValue = 0.8;
    await tester.pumpAndSettle();
    _expectControlScale(tester, 0.8);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await tester.pumpAndSettle();
    _expectControlScale(tester, 1.5);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpCustomerControl(WidgetTester tester) => tester.pumpWidget(
  GetMaterialApp(
    theme: light().copyWith(platform: TargetPlatform.iOS),
    home: Scaffold(
      body: CustomButton(width: 300, buttonText: 'Continue', onPressed: () {}),
    ),
  ),
);

void _expectControlScale(WidgetTester tester, double expectedScale) {
  final label = find.text('Continue');
  expect(label, findsOneWidget);
  final text = tester.widget<Text>(label);
  final baseSize = text.style!.fontSize!;
  expect(baseSize, 16);
  expect(
    MediaQuery.textScalerOf(tester.element(label)).scale(baseSize),
    closeTo(baseSize * expectedScale, 0.001),
  );

  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: label, matching: find.byType(RichText)),
  );
  expect(
    paragraph.textScaler.scale(baseSize),
    closeTo(baseSize * expectedScale, 0.001),
  );
}
