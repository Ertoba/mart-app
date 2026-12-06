import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/helper/module_helper.dart';
import 'package:sixam_mart/helper/stock_error_message.dart';
import 'package:sixam_mart/util/app_constants.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.testMode = true;
    final Map<String, Map<String, String>> translations = <String, Map<String, String>>{};
    for (final String locale in <String>['ka', 'en', 'ru']) {
      translations[locale] = Map<String, String>.from(jsonDecode(File('assets/language/$locale.json').readAsStringSync()) as Map);
    }
    Get.addTranslations(translations);
    Get.locale = const Locale('ka');
  });
  tearDown(Get.reset);

  test('known legacy stock errors translate without changing the product name', () {
    expect(StockErrorMessage.localize(null, 'SAMSUNG A41 Is out of stock'), 'SAMSUNG A41 — მარაგში აღარ არის');
    expect(StockErrorMessage.localize(null, 'Apple iPhone 16 is out of stock.'), 'Apple iPhone 16 — მარაგში აღარ არის');
    expect(StockErrorMessage.localize(null, 'Payment failed'), isNull);
    expect(StockErrorMessage.localize(null, 'Something is out of stock but payment is unknown'), isNull);
  });

  test('structured stock errors use only known codes and keep product names literal', () {
    expect(StockErrorMessage.localize(<String, dynamic>{'code': 'out_of_stock'}, null), 'out_of_stock'.tr);
    expect(StockErrorMessage.localize(<String, dynamic>{'errors': <Map<String, dynamic>>[<String, dynamic>{'code': 'item_out_of_stock', 'item_name': 'Sony XM5'}]}, null), 'Sony XM5 — მარაგში აღარ არის');
    expect(StockErrorMessage.localize(<String, dynamic>{'code': 'payment_failed'}, null), isNull);
  });

  test('generic module labels translate but admin-assigned labels are preserved', () {
    expect(ModuleHelper.moduleDisplayName(AppConstants.grocery, moduleName: 'Grocery'), 'სურსათი');
    expect(ModuleHelper.moduleDisplayName(AppConstants.pharmacy, moduleName: 'Pharmacy'), 'აფთიაქი');
    expect(ModuleHelper.moduleDisplayName(AppConstants.ecommerce, moduleName: 'ტექნიკა'), 'ტექნიკა');
    expect(ModuleHelper.moduleDisplayName(AppConstants.ecommerce, moduleName: 'MILI Tech'), 'MILI Tech');
  });

  test('audit search wallet and inventory labels exist in all supported locales', () {
    for (final String locale in <String>['ka', 'en', 'ru']) {
      final Map map = jsonDecode(File('assets/language/$locale.json').readAsStringSync()) as Map;
      for (final String key in <String>['search_for', 'pro_subscription_transactions', 'item_out_of_stock_message', 'grocery', 'pharmacy', 'add_fund_to_wallet', 'add_fund_form_secured_digital_payment_gateways']) {
        expect(map[key], isA<String>(), reason: '$locale $key');
      }
      expect(map['item_out_of_stock_message'], contains('@item'));
    }
    expect('search_for'.tr, 'მოძებნეთ');
    expect('add_fund_to_wallet'.tr, 'საფულის შევსება');
    expect('pro_subscription_transactions'.tr, 'Pro გამოწერის ტრანზაქციები');
  });
}
