import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/station_report.dart';

/// حفظ آخر تقرير محسوب على الجهاز لكل (مستخدم + فترة)، فتظهر الأرقام فوراً
/// عند فتح الشاشة قبل إعادة الحساب من الطلبات الحيّة.
class ReportsLocalCache {
  ReportsLocalCache(this._prefs);

  final SharedPreferences _prefs;

  static String _key(String uid, ReportPeriod period) =>
      'report_cache_v2_${uid}_${period.name}';

  StationReport? read(String uid, ReportPeriod period) {
    final raw = _prefs.getString(_key(uid, period));
    if (raw == null) return null;
    try {
      return StationReport.fromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (error) {
      debugPrint('تعذّر قراءة كاش التقرير: $error');
      return null;
    }
  }

  Future<void> write(String uid, ReportPeriod period, StationReport report) {
    return _prefs.setString(_key(uid, period), jsonEncode(report.toMap()));
  }
}
