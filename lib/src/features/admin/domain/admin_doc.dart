import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// وثيقة Firestore عامة للوحة المشرف.
///
/// أقسام المشرف تقرأ مجموعات كثيرة (مستخدمون، تذاكر، باقات، محافظ...)
/// بحقول قد تختلف بين الإصدارات، فنقرأها بقرّاء متسامحين بدل نماذج صارمة
/// تنكسر عند غياب حقل.
@immutable
class AdminDoc {
  const AdminDoc(this.id, this.data, {this.parentId});

  factory AdminDoc.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> s) =>
      AdminDoc(s.id, s.data() ?? const {},
          parentId: s.reference.parent.parent?.id);

  final String id;
  final Map<String, dynamic> data;

  /// معرّف الوثيقة الأم (مثل المحطة لتقييم داخل stations/{id}/reviews).
  final String? parentId;

  /// نص؛ يجرّب أكثر من مفتاح بالترتيب ويعيد أول قيمة غير فارغة.
  String str(String key, [List<String> alt = const []]) {
    for (final k in [key, ...alt]) {
      final v = data[k];
      if (v == null) continue;
      final s = v is String ? v : v.toString();
      if (s.trim().isNotEmpty) return s;
    }
    return '';
  }

  double number(String key, [double fallback = 0]) {
    final v = data[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  bool flag(String key, {bool fallback = false}) {
    final v = data[key];
    return v is bool ? v : fallback;
  }

  DateTime? date(String key, [List<String> alt = const []]) {
    for (final k in [key, ...alt]) {
      final d = readAdminTime(data[k]);
      if (d != null) return d;
    }
    return null;
  }

  Map<String, dynamic> map(String key) {
    final v = data[key];
    return v is Map ? Map<String, dynamic>.from(v) : const {};
  }

  List<String> strings(String key) {
    final v = data[key];
    return v is List ? v.map((e) => '$e').toList() : const [];
  }

  /// أحدث وقت معروف للوثيقة (للترتيب).
  DateTime get sortTime =>
      date('createdAt', const ['updatedAt', 'collectedAt']) ?? DateTime(2000);
}

/// يقرأ الوقت بأي صيغة مخزّنة: Timestamp، نص ISO، أو ملّي ثانية.
DateTime? readAdminTime(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  return null;
}

List<AdminDoc> newestFirst(Iterable<AdminDoc> docs) =>
    docs.toList()..sort((a, b) => b.sortTime.compareTo(a.sortTime));
