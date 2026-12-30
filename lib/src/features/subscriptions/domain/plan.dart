import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

/// باقة اشتراك تُعرّفها الإدارة، ويشترك بها صاحب المحطة.
@immutable
class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.durationMonths,
    required this.graceDays,
    required this.autoRenew,
    required this.features,
    required this.active,
  });

  final String id;
  final String name;
  final String description;
  final double price;
  final int durationMonths;
  final int graceDays;
  final bool autoRenew;
  final List<String> features;
  final bool active;

  factory Plan.fromMap(String id, Map<String, dynamic> m) => Plan(
        id: id,
        name: readAs<String>(m['name']) ?? 'باقة',
        description: readAs<String>(m['description']) ?? '',
        price: readNum(m['price'])?.toDouble() ?? 0,
        durationMonths: readNum(m['durationMonths'])?.toInt() ?? 1,
        graceDays: readNum(m['graceDays'])?.toInt() ?? 0,
        autoRenew: readAs<bool>(m['autoRenew']) ?? false,
        features:
            (readAs<List<dynamic>>(m['features']))?.map((e) => e.toString()).toList() ?? const [],
        active: readAs<bool>(m['active']) ?? true,
      );
}

/// اشتراك محطة في باقة.
@immutable
class Subscription {
  const Subscription({
    required this.id,
    required this.ownerId,
    required this.stationId,
    required this.stationName,
    required this.planId,
    required this.planName,
    required this.price,
    required this.status,
    this.isTrial = false,
    this.expiresAt,
    this.createdAt,
  });

  final String id;
  final String ownerId;
  final String stationId;
  final String stationName;
  final String planId;
  final String planName;
  final double price;
  final String status;

  /// تجربة مجانية فعّلها المشرف: المحطة تُعامَل كمشتركة حتى [expiresAt].
  final bool isTrial;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  /// طلب اشتراك في باقة مدفوعة ينتظر أن تفعّله الإدارة بعد الدفع.
  bool get isPending => status == 'pending';

  bool get isActive =>
      status == 'active' &&
      (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  int get daysLeft => expiresAt == null
      ? 0
      : expiresAt!.difference(DateTime.now()).inDays;

  factory Subscription.fromMap(String id, Map<String, dynamic> m) {
    final exp = m['expiresAt'];
    final cr = m['createdAt'];
    return Subscription(
      id: id,
      ownerId: readAs<String>(m['ownerId']) ?? '',
      stationId: readAs<String>(m['stationId']) ?? '',
      stationName: readAs<String>(m['stationName']) ?? '',
      planId: readAs<String>(m['planId']) ?? '',
      planName: readAs<String>(m['planName']) ?? '',
      price: readNum(m['price'])?.toDouble() ?? 0,
      status: readAs<String>(m['status']) ?? 'active',
      isTrial: readAs<bool>(m['isTrial']) ?? false,
      expiresAt: exp is Timestamp ? exp.toDate() : null,
      createdAt: cr is Timestamp ? cr.toDate() : null,
    );
  }
}

/// معرّف «باقة» التجربة المجانية في مستندات subscriptions.
const kTrialPlanId = 'free_trial';
