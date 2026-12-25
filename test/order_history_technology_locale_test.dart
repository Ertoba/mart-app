import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/order/domain/models/order_model.dart';
import 'package:sixam_mart/features/order/helper/order_delivered_copy.dart';
import 'package:sixam_mart/features/order/widgets/order_status_history_sheet.dart';

Map<String, String> language(String code) =>
    (jsonDecode(File('assets/language/$code.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value.toString()));

const statusKeys = <String?, String>{
  'ecommerce': 'order_delivered_technology_message',
  'food': 'enjoy_your_food',
  'grocery': 'order_delivered_grocery_message',
  'pharmacy': 'order_delivered_pharmacy_message',
  'parcel': 'reached_your_destination_thanks_for_choosing',
  null: 'order_delivered_generic_message',
  'unknown': 'order_delivered_generic_message',
};
const historyKeys = <String?, String>{
  'ecommerce': 'order_history_technology_delivered',
  'food': 'will_enjoy_your_food',
  'grocery': 'order_history_grocery_delivered',
  'pharmacy': 'order_history_pharmacy_delivered',
  'parcel': 'order_history_generic_delivered',
  null: 'order_history_generic_delivered',
  'unknown': 'order_history_generic_delivered',
};

const preparingKeys = <String?, String>{
  'ecommerce': 'your_item_are_preparing',
  'food': 'order_history_preparing_food',
  'grocery': 'order_history_preparing_grocery',
  'pharmacy': 'order_history_preparing_pharmacy',
  'parcel': 'order_history_preparing_parcel',
  null: 'order_history_preparing_generic',
  'unknown': 'order_history_preparing_generic',
};

void main() {
  final ka = language('ka');
  setUp(() {
    Get.addTranslations({'ka_GE': ka, 'en_US': language('en')});
    Get.locale = const Locale('ka', 'GE');
  });
  tearDown(() => Get.reset());

  test('order history labels are localized for all supported languages', () {
    expect(ka['order_handover'], 'შეკვეთის გადაცემა');
    expect(ka['out_for_delivery'], 'მზად არის მიწოდებისთვის');
    expect(ka['order_history_technology_delivered'], 'ისიამოვნეთ თქვენი შეკვეთით!');
    expect(ka['your_item_are_preparing'], 'თქვენი ნივთი მზადდება');
    for (final locale in ['ka', 'en', 'ru']) {
      expect(language(locale)['order_history_technology_delivered'], isNotEmpty);
    }
  });

  test('module-specific delivered messages use the correct brand and locale', () {
    for (final entry in statusKeys.entries) {
      expect(orderDeliveredStatusKey(entry.key), entry.value);
      for (final locale in ['ka', 'en', 'ru']) {
        final message = language(locale)[entry.value]!;
        expect(message, contains(locale == 'ka' ? 'მილი' : 'MILI'));
        expect(message, isNot(contains('6amMart')));
      }
    }
    expect(orderDeliveredStatusKey('food', orderType: 'parcel'),
        'reached_your_destination_thanks_for_choosing');
    expect(ka['order_delivered_technology_message'],
        'ისიამოვნეთ თქვენი შეკვეთით და გმადლობთ, რომ აირჩიეთ მილი!');
    expect(ka['order_delivered_pharmacy_message'], contains('ჯანმრთელობას'));
    expect(ka['enjoy_your_food'], contains('კერძებით'));
  });

  for (final moduleType in historyKeys.keys) {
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
      final expectedKey = historyKeys[moduleType]!;
      expect(orderDeliveredHistoryKey(moduleType), expectedKey);
      final preparingKey = preparingKeys[moduleType]!;
      expect(orderPreparingHistoryKey(moduleType), preparingKey);
      expect(find.text(ka[preparingKey]!), findsOneWidget);
      expect(find.text(ka[expectedKey]!), findsOneWidget);
      if (moduleType != 'food') {
        expect(find.text(ka['will_enjoy_your_food']!), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
