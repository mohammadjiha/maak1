import 'package:flutter/foundation.dart';

import '../../account_type/domain/account_type.dart';
import '../../../core/data/safe_read.dart';

@immutable
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.accountType,
    required this.city,
    required this.district,
    required this.region,
    this.latitude,
    this.longitude,
    this.stationId,
    this.photoUrl = '',
    this.blocked = false,
    this.disabled = false,
    this.suspendReason = '',
    this.createdAt,
    this.driverStationId = '',
  });

  final String uid;
  final String fullName;
  final String email;
  final String phone;
  final AccountType accountType;
  /// المحافظة.
  final String city;

  /// اللواء داخل المحافظة.
  final String district;

  /// التجمّع السكاني داخل اللواء.
  final String region;
  final double? latitude;
  final double? longitude;

  /// معرّف المحطة التي يملكها هذا المستخدم (لأصحاب المحطات فقط).
  final String? stationId;

  /// صورة الملف الشخصي التي يظهر بها المستخدم للجميع.
  final String photoUrl;

  /// يضبطهما المشرف فقط (لا يكتبهما التطبيق في toMap، والقواعد تمنع
  /// المستخدم من تغييرهما). الحساب المحظور/المعطّل لا يدخل التطبيق.
  final bool blocked;
  final bool disabled;

  /// رسالة المشرف لصاحب الحساب المسكّر (سبب الإغلاق)، تظهر له عند فتح
  /// التطبيق. يكتبها المشرف وحده مثل الحظر والتعطيل.
  final String suspendReason;

  /// تاريخ إنشاء الحساب: يُكتب مرة واحدة عند إكمال التسجيل (لوحة المشرف
  /// تعرض منه «تاريخ الانضمام» وتبني منه منحنى التسجيلات).
  final DateTime? createdAt;

  /// محطة يعمل هذا الحساب مندوباً لها (بدعوة منها)، فارغ = ليس مندوباً.
  /// يُكتب بالانضمام وتركه فقط (لا يدخل toMap، فحفظ الملف لا يمسّه).
  final String driverStationId;

  bool get isDriver => driverStationId.isNotEmpty;

  bool get isSuspended => blocked || disabled;

  Map<String, dynamic> toMap() => {
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'accountType': accountType.id,
        'city': city,
        'district': district,
        'region': region,
        if (latitude != null && longitude != null)
          'location': {'lat': latitude, 'lng': longitude},
        if (stationId != null) 'stationId': stationId,
        // الصورة يكتبها مسار رفع الصورة وحده؛ حفظ البيانات بدونها (قيمة
        // فارغة) كان يمحو صورة المستخدم.
        if (photoUrl.isNotEmpty) 'photoUrl': photoUrl,
        if (createdAt != null)
          'createdAt': createdAt!.toUtc().toIso8601String(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    final location = readMap(map['location']);
    return UserProfile(
      uid: uid,
      fullName: readAs<String>(map['fullName']) ?? '',
      email: readAs<String>(map['email']) ?? '',
      phone: readAs<String>(map['phone']) ?? '',
      accountType:
          AccountType.fromId(readAs<String>(map['accountType'])) ??
              AccountType.customer,
      city: readAs<String>(map['city']) ?? '',
      district: readAs<String>(map['district']) ?? '',
      region: readAs<String>(map['region']) ?? '',
      latitude: readNum(location?['lat'])?.toDouble(),
      longitude: readNum(location?['lng'])?.toDouble(),
      stationId: readAs<String>(map['stationId']),
      photoUrl: readAs<String>(map['photoUrl']) ?? '',
      blocked: readAs<bool>(map['blocked']) ?? false,
      disabled: readAs<bool>(map['disabled']) ?? false,
      suspendReason: readAs<String>(map['suspendReason']) ?? '',
      createdAt: DateTime.tryParse(readAs<String>(map['createdAt']) ?? ''),
      driverStationId: readAs<String>(map['driverStationId']) ?? '',
    );
  }
}
