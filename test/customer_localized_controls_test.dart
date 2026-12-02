import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/widgets/custom_button.dart';
import 'package:sixam_mart/features/item/domain/models/item_review_model.dart';
import 'package:sixam_mart/features/item/widgets/item_review_feedback.dart';

Map<String, String> language(String code) =>
    (jsonDecode(File('assets/language/$code.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value.toString()));

Widget harness(
  Widget child, {
  required double width,
  required double scale,
  TextDirection direction = TextDirection.ltr,
}) => GetMaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      size: Size(width, 1000),
      textScaler: TextScaler.linear(scale),
    ),
    child: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(child: child),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final ka = language('ka');
  setUp(() {
    Get.addTranslations({'ka_GE': ka, 'en_US': language('en')});
    Get.locale = const Locale('ka', 'GE');
  });
  tearDown(() => Get.reset());

  test(
    'Georgian cart, courier bonus and all five rating descriptions are complete',
    () {
      expect(ka.values.where((value) => value.contains('ურიკ')), isEmpty);
      expect(ka['all_carts'], 'ყველა კალათა');
      expect(ka['cart'], 'კალათა');
      expect(ka['delivery_tips'], 'კურიერის ბონუსი');
      expect(
        ka['tips_goes_to_deliveryman'],
        contains('სრულად გადაეცემა კურიერს'),
      );
      expect(ka['tips_goes_to_deliveryman'], isNot(contains('რჩევ')));
      for (final label in ['excellent', 'good', 'average', 'below', 'poor']) {
        expect(ka['rating_$label'], matches(RegExp(r'[ა-ჰ]')));
      }
    },
  );

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final direction in TextDirection.values) {
        testWidgets(
          'order buttons contain Georgian labels width=$width scale=$scale $direction',
          (tester) async {
            tester.view.physicalSize = Size(width, 1000);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            for (final label in [
              ka['reorder']!,
              ka['track_order']!,
              ka['details']!,
            ]) {
              var taps = 0;
              await tester.pumpWidget(
                harness(
                  CustomButton(
                    width: 120,
                    height: 40,
                    buttonText: label,
                    fontSize: 14,
                    onPressed: () => taps++,
                  ),
                  width: width,
                  scale: scale,
                  direction: direction,
                ),
              );
              expect(tester.takeException(), isNull);
              final box = tester.getRect(find.byType(TextButton));
              final text = tester.getRect(find.text(label));
              expect(box.left, lessThanOrEqualTo(text.left));
              expect(box.right, greaterThanOrEqualTo(text.right));
              expect(box.top, lessThanOrEqualTo(text.top));
              expect(box.bottom, greaterThanOrEqualTo(text.bottom));
              await tester.tap(find.byType(TextButton));
              expect(taps, 1);
            }
          },
        );

        testWidgets(
          'rating labels and retry fit width=$width scale=$scale $direction',
          (tester) async {
            tester.view.physicalSize = Size(width, 1000);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            var retries = 0;
            await tester.pumpWidget(
              harness(
                Column(
                  children: [
                    ItemRatingSummary(
                      average: 4.5,
                      totalReviews: 12,
                      breakdown: [
                        for (var star = 5; star >= 1; star--)
                          RatingBreakdown(
                            star: star,
                            count: 2,
                            label: 'server-label',
                          ),
                      ],
                    ),
                    ItemReviewLoadError(onRetry: () => retries++),
                  ],
                ),
                width: width,
                scale: scale,
                direction: direction,
              ),
            );
            expect(tester.takeException(), isNull);
            for (final label in [
              'excellent',
              'good',
              'average',
              'below',
              'poor',
            ]) {
              expect(find.text(ka['rating_$label']!), findsOneWidget);
            }
            expect(find.text('Excellent'), findsNothing);
            expect(find.text('Poor'), findsNothing);
            expect(find.byType(CircularProgressIndicator), findsNothing);
            await tester.tap(find.text(ka['retry']!));
            expect(retries, 1);
          },
        );
      }
    }
  }

  testWidgets('loading button text also wraps instead of overflowing', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        const CustomButton(
          width: 90,
          height: 32,
          buttonText: 'unused',
          isLoading: true,
        ),
        width: 320,
        scale: 2,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
