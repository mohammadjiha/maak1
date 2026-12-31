import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

/// نوع التنبيه لتحديد الأيقونة واللون.
enum AlertKind {
  newOrder('new_order'),
  accepted('accepted'),
  onTheWay('on_the_way'),
  arrived('arrived'),
  delivered('delivered'),
  cancelled('cancelled'),
  announcement('announcement'),
  support('support'),
  edited('edited'),
  general('general');

  const AlertKind(this.id);
  final String id;

  static AlertKind fromId(String? id) =>
      values.firstWhere((k) => k.id == id, orElse: () => AlertKind.general);
}

/// تنبيه داخل التطبيق يظهر في مركز التنبيهات ويُحفظ على الجهاز.
@immutable
class AppAlert {
  const AppAlert({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.orderId,
    this.target,
    this.read = false,
  });

  /// معرّف فريد يمنع تكرار التنبيه نفسه (عادة orderId + الحدث).
  final String id;
  final AlertKind kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? orderId;

  /// الشاشة التي يفتحها الضغط عليه (حمولة مثل `ticket:<id>`)؛ تنبيه طلب
  /// بلا [target] يفتح الطلب نفسه.
  final String? target;
  final bool read;

  /// حمولة فتح الشاشة المعنية، أو null إن لم يكن له وجهة.
  String? get payload =>
      target ?? (orderId == null ? null : 'order:$orderId');

  AppAlert copyWith({bool? read}) => AppAlert(
        id: id,
        kind: kind,
        title: title,
        body: body,
        createdAt: createdAt,
        orderId: orderId,
        target: target,
        read: read ?? this.read,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind.id,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        if (orderId != null) 'orderId': orderId,
        if (target != null) 'target': target,
        'read': read,
      };

  factory AppAlert.fromMap(Map<String, dynamic> m) => AppAlert(
        id: readAs<String>(m['id']) ?? '',
        kind: AlertKind.fromId(readAs<String>(m['kind'])),
        title: readAs<String>(m['title']) ?? '',
        body: readAs<String>(m['body']) ?? '',
        createdAt:
            DateTime.tryParse(readAs<String>(m['createdAt']) ?? '') ?? DateTime.now(),
        orderId: readAs<String>(m['orderId']),
        target: readAs<String>(m['target']),
        read: readAs<bool>(m['read']) ?? false,
      );

  /// معرّف رقمي ثابت للإشعار المحلي مشتق من [id].
  int get notificationId => id.hashCode & 0x7fffffff;
}
