import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/station_report.dart';

/// آخر تقرير محسوب محفوظاً على الجهاز، مع وقت حسابه.
@immutable
class CachedReport {
  const CachedReport({required this.report, required this.computedAt});

  final StationReport report;
  final DateTime computedAt;
}

/// حفظ آخر تقرير محسوب على الجهاز لكل (حساب + محطة + فترة)، فتظهر أرقام
/// فوراً عند فتح الشاشة قبل إعادة الحساب من الطلبات الحيّة.
///
/// المفتاح يضم المحطة مع الحساب: لو تغيّرت محطة الحساب لا يظهر تقرير محطة
/// أخرى، ولا يرى حساب آخر على نفس الجهاز تقرير غيره. الشاشة تعرض المحفوظ
/// دائماً كـ«آخر أرقام محفوظة» بوقتها، لا كبيانات مؤكَّدة من الخادم.
class ReportsLocalCache {
  ReportsLocalCache(this._prefs);

  final SharedPreferences _prefs;

  static String _key(String uid, String stationId, ReportPeriod period) =>
      'report_cache_v3_${uid}_${stationId}_${period.name}';

  CachedReport? read(String uid, String stationId, ReportPeriod period) {
    final raw = _prefs.getString(_key(uid, stationId, period));
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final at = DateTime.tryParse(m['computedAt'] as String? ?? '');
      if (at == null) return null;
      return CachedReport(
        report: StationReport.fromMap(m['report'] as Map<String, dynamic>),
        computedAt: at,
      );
    } catch (error) {
      debugPrint('تعذّر قراءة كاش التقرير: $error');
      return null;
    }
  }

  Future<void> write(
    String uid,
    String stationId,
    ReportPeriod period,
    StationReport report, {
    DateTime? at,
  }) {
    return _prefs.setString(
      _key(uid, stationId, period),
      jsonEncode({
        'computedAt': (at ?? DateTime.now()).toUtc().toIso8601String(),
        'report': report.toMap(),
      }),
    );
  }
}
