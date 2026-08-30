import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/onboarding/application/onboarding_providers.dart';

/// معرّف ثابت لهذا الجهاز/التثبيت، يُحفظ محلياً. يُستخدم لقفل توصيل الطلب
/// على جهاز واحد فيمنع تشتّت الموقع عند فتح الحساب على أكثر من جهاز.
final deviceIdProvider = Provider<String>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  var id = prefs.getString('device_id');
  if (id == null || id.isEmpty) {
    final rnd = Random();
    id = 'dev_${DateTime.now().microsecondsSinceEpoch}_'
        '${rnd.nextInt(0x7fffffff)}';
    prefs.setString('device_id', id);
  }
  return id;
});
