import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/order/domain/models/order_model.dart';
import 'package:sixam_mart/features/order/widgets/order_status_history_sheet.dart';

Map<String, String> language(String code) =>
    (jsonDecode(File('assets/language/$code.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value.toString()));

void main() {
  final ka = language('ka');
  setUp(() {
    Get.addTranslations({'ka_GE': ka, 'en_US': language('en')});
    Get.locale = const Locale('ka', 'GE');
  });
  tearDown(() => Get.reset());

  test('order history labels are localized for all supported languages', () {
    expect(ka['order_handover'], 'შეკვეთა გადაეცა');
    expect(ka['out_for_delivery'], 'მზად არის მიწოდებისთვის');
    expect(ka['order_history_technology_delivered'], 'გმადლობთ შეკვეთისთვის!');
    for (final locale in ['ka', 'en', 'ru']) {
      expect(language(locale)['order_history_technology_delivered'], isNotEmpty);
    }
  });

  for (final moduleType in <String?>['ecommerce', 'food', 'grocery', null]) {
    testWidgets('history delivered description for $moduleType', (tester) async {
      await tester.pumpWidget(GetMaterialApp(
        locale: const Locale('ka', 'GE'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrderStatusHistorySheet(
              order: OrderModel(moduleType: moduleType, orderStatus: 'pending'),
            ),
          ),
        ),
      ));
      final technology = moduleType == 'ecommerce';
      expect(find.text(ka['order_history_technology_delivered']!),
          technology ? findsOneWidget : findsNothing);
      expect(find.text(ka['will_enjoy_your_food']!),
          technology ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
