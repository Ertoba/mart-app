import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final plist = File(
    'ios/Runner/Info.plist',
  ).readAsStringSync().replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

  // Source-level branding guards. An exported IPA must also be inspected;
  // these checks cannot rename an older application already on a device.
  for (final key in [
    'CFBundleDisplayName',
    'CFBundleName',
    'FacebookDisplayName',
  ]) {
    test('Customer iOS $key uses MILI branding', () {
      final entries = RegExp(
        '<key>\\s*$key\\s*</key>\\s*<string>([^<]*)</string>',
      ).allMatches(plist).toList();
      expect(entries, hasLength(1), reason: 'One string value for $key.');
      expect(entries.single.group(1)!.trim(), 'მილი');
    });
  }

  test('localized iOS display names cannot override MILI branding', () {
    final localizedNames = Directory('ios/Runner')
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((file) => file.path.endsWith('InfoPlist.strings'));

    for (final file in localizedNames) {
      final contents = file.readAsStringSync();
      for (final key in ['CFBundleDisplayName', 'CFBundleName']) {
        final entries = RegExp(
          '"?$key"?\\s*=\\s*"([^"]*)"\\s*;',
        ).allMatches(contents);
        for (final entry in entries) {
          expect(entry.group(1), 'მილი', reason: '${file.path}: $key');
        }
      }
    }
  });
}
