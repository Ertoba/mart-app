import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/order/helper/reorder_copy.dart';

Map<String, dynamic> language(String code) =>
    jsonDecode(File('assets/language/$code.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('last-order cards use their matching module type, never a restaurant default', () {
    expect(reorderResetDescriptionKey(null, 'ecommerce'), 'reorder_reset_store');
    expect(reorderResetDescriptionKey(null, 'food'), 'reorder_reset_restaurant');
    expect(reorderResetDescriptionKey('', 'pharmacy'), 'reorder_reset_pharmacy');
    expect(reorderResetDescriptionKey(null, 'grocery'), 'reorder_reset_market');
    expect(reorderResetDescriptionKey('ecommerce', 'food'), 'reorder_reset_store');
    expect(reorderResetDescriptionKey(null, null), 'reorder_reset_store');
  });

  test('the reorder warning is localized for all supported languages', () {
    for (final locale in ['ka', 'en', 'ru']) {
      final labels = language(locale);
      for (final moduleType in ['food', 'ecommerce', 'pharmacy', 'grocery']) {
        expect(labels[reorderResetDescriptionKey(moduleType, null)], isNotEmpty);
      }
    }
    final ka = language('ka');
    expect(ka['reorder_reset_store'], contains('ამ მაღაზიის'));
    expect(ka['reorder_reset_store'], isNot(contains('სხვა')));
    expect(ka['reorder_reset_restaurant'], contains('ამ რესტორნის'));
    expect(ka['reorder_reset_pharmacy'], contains('ამ აფთიაქის'));
    expect(ka['reorder_reset_market'], contains('ამ მარკეტის'));
    expect(ka['items_added_to_cart'], 'ნივთი წარმატებით დაემატა კალათაში');
  });
}
