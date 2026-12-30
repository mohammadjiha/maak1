import 'dart:math';

import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

/// مندوب توصيل لمحطة: حساب مستقل انضم بدعوة من صاحب المحطة.
///
/// وثيقته في `stations/{stationId}/drivers/{uid}`، وحقل [active] وحده يحدّد
/// وصوله: صاحب المحطة يوقفه فيفقد فوراً رؤية أي طلب (تفرضه القواعد).
@immutable
class StationDriver {
  const StationDriver({
    required this.uid,
    required this.name,
    this.phone = '',
    this.active = true,
    this.joinedAt,
  });

  final String uid;
  final String name;
  final String phone;
  final bool active;
  final DateTime? joinedAt;

  factory StationDriver.fromMap(String uid, Map<String, dynamic> m) =>
      StationDriver(
        uid: uid,
        name: readAs<String>(m['name']) ?? '',
        phone: readAs<String>(m['phone']) ?? '',
        active: readAs<bool>(m['active']) ?? false,
        joinedAt: _time(m['joinedAt']),
      );

  StationDriver copyWith({bool? active}) => StationDriver(
        uid: uid,
        name: name,
        phone: phone,
        active: active ?? this.active,
        joinedAt: joinedAt,
      );
}

/// دعوة انضمام لمرة واحدة (`driverInvites/{code}`)، تنتهي بعد [kInviteTtl].
@immutable
class DriverInvite {
  const DriverInvite({
    required this.code,
    required this.stationId,
    this.expiresAt,
    this.usedBy = '',
  });

  final String code;
  final String stationId;
  final DateTime? expiresAt;
  final String usedBy;

  bool get isUsed => usedBy.isNotEmpty;
  bool isExpired([DateTime? now]) =>
      expiresAt != null && (now ?? DateTime.now()).isAfter(expiresAt!);

  factory DriverInvite.fromMap(String code, Map<String, dynamic> m) =>
      DriverInvite(
        code: code,
        stationId: readAs<String>(m['stationId']) ?? '',
        expiresAt: _time(m['expiresAt']),
        usedBy: readAs<String>(m['usedBy']) ?? '',
      );
}

/// مدة صلاحية الدعوة (القواعد تسمح بأقل من 8 أيام).
const kInviteTtl = Duration(days: 7);

/// رمز دعوة من 8 رموز بلا أحرف ملتبسة (O/0، I/1)، بمولّد آمن.
String generateInviteCode([Random? random]) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rnd = random ?? Random.secure();
  return List.generate(8, (_) => alphabet[rnd.nextInt(alphabet.length)])
      .join();
}

/// يوحّد ما يكتبه المندوب: حروف كبيرة بلا فراغات أو شرطات.
String normalizeInviteCode(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');

/// أسباب جاهزة لـ«تعذّر التوصيل» (تظهر للمحطة وللعميل).
const kDeliveryIssueReasons = [
  'العميل لا يرد على الهاتف',
  'العنوان غير صحيح أو لم أجده',
  'العميل غير موجود في الموقع',
  'العميل رفض الاستلام',
  'مشكلة في المركبة',
  'سبب آخر',
];

DateTime? _time(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  try {
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}
