import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/order/domain/models/order_model.dart';
import 'package:sixam_mart/features/order/widgets/order_details_info_widgets/order_item_status_section.dart';

Map<String, String> language(String code) =>
    (jsonDecode(File('assets/language/$code.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value.toString()));

void main() {
  setUp(() {
    Get.addTranslations({'ka_GE': language('ka')});
    Get.locale = const Locale('ka', 'GE');
  });
  tearDown(() => Get.reset());

  test('cash on delivery describes chosen method, not completed payment', () {
    for (final status in ['unpaid', 'paid', 'partially_paid']) {
      final summary = OrderItemStatusSection.orderTypeAndPaymentSummary(
        OrderModel(orderType: 'delivery', paymentMethod: 'cash_on_delivery',
            paymentStatus: status),
      );
      expect(summary, 'შეკვეთის ტიპი არის სახლში მიწოდება და არჩეულია ადგილზე გადახდის მეთოდი.');
      expect(summary, isNot(contains('გადახდილია')));
      expect(summary, isNot(contains('&')));
    }
  });

  test('other unpaid methods do not claim payment completion', () {
    final summary = OrderItemStatusSection.orderTypeAndPaymentSummary(
      OrderModel(orderType: 'delivery', paymentMethod: 'digital_payment',
          paymentStatus: 'unpaid'),
    );
    expect(summary, contains('და გადახდის მეთოდი: ბარათით გადახდა'));
    expect(summary, isNot(contains('გადახდილია')));
  });

  test('confirmed paid digital payment keeps paid status', () {
    final summary = OrderItemStatusSection.orderTypeAndPaymentSummary(
      OrderModel(orderType: 'delivery', paymentMethod: 'digital_payment',
          paymentStatus: 'paid'),
    );
    expect(summary, contains('და გადახდილია'));
  });
}
