import 'package:flutter/foundation.dart';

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
    this.read = false,
  });

  /// معرّف فريد يمنع تكرار التنبيه نفسه (عادة orderId + الحدث).
  final String id;
  final AlertKind kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? orderId;
  final bool read;

  AppAlert copyWith({bool? read}) => AppAlert(
        id: id,
        kind: kind,
        title: title,
        body: body,
        createdAt: createdAt,
        orderId: orderId,
        read: read ?? this.read,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind.id,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        if (orderId != null) 'orderId': orderId,
        'read': read,
      };

  factory AppAlert.fromMap(Map<String, dynamic> m) => AppAlert(
        id: m['id'] as String? ?? '',
        kind: AlertKind.fromId(m['kind'] as String?),
        title: m['title'] as String? ?? '',
        body: m['body'] as String? ?? '',
        createdAt:
            DateTime.tryParse(m['createdAt'] as String? ?? '') ?? DateTime.now(),
        orderId: m['orderId'] as String?,
        read: m['read'] as bool? ?? false,
      );

  /// معرّف رقمي ثابت للإشعار المحلي مشتق من [id].
  int get notificationId => id.hashCode & 0x7fffffff;
}
