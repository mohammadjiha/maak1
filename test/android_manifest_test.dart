// أندرويد 11+: canLaunchUrl يعيد «لا» لأي مخطط غير مصرَّح به في <queries>، فكانت
// أزرار الاتصال والخرائط وواتساب لا تعمل على الهاتف.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final queries = manifest.substring(
      manifest.indexOf('<queries>'), manifest.indexOf('</queries>'));

  for (final scheme in ['tel', 'https', 'geo']) {
    test('مخطط $scheme مصرَّح به', () {
      expect(queries, contains('android:scheme="$scheme"'));
    });
  }

  test('لا إذن موقع في الخلفية', () {
    expect(manifest,
        isNot(contains('<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION"')));
  });
}
