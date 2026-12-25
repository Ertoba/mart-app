import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/helper/date_converter.dart';

Map<String, String> language(String code) =>
    (jsonDecode(File('assets/language/$code.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value.toString()));

void main() {
  setUp(() {
    Get.addTranslations({
      'ka_GE': language('ka'),
      'en_US': language('en'),
      'ru_RU': language('ru'),
    });
  });
  tearDown(() => Get.reset());

  final now = DateTime(2027, 1, 1, 0, 5);

  test('Georgian notification headers use calendar days and localized months', () {
    Get.locale = const Locale('ka', 'GE');
    expect(DateConverter.convertTodayYesterdayDate('2027-01-01 00:01:00', now: now), 'დღეს');
    expect(DateConverter.convertTodayYesterdayDate('2026-12-31 23:58:00', now: now), 'გუშინ');
    expect(DateConverter.convertTodayYesterdayDate('2026-12-25 14:30:00', now: now), '25 დეკემბერი 2026');
  });

  test('English and Russian remain localized independently', () {
    Get.locale = const Locale('en', 'US');
    expect(DateConverter.convertTodayYesterdayDate('2027-01-01 00:01:00', now: now), 'Today');
    expect(DateConverter.convertTodayYesterdayDate('2026-12-25 14:30:00', now: now), '25 Dec 2026');
    Get.locale = const Locale('ru', 'RU');
    expect(DateConverter.convertTodayYesterdayDate('2026-12-25 14:30:00', now: now), '25 декабря 2026');
  });
}
