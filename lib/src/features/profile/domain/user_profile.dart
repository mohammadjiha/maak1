import 'package:flutter/foundation.dart';

import '../../account_type/domain/account_type.dart';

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
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    final location = map['location'] as Map<String, dynamic>?;
    return UserProfile(
      uid: uid,
      fullName: map['fullName'] as String? ?? '',
      email: map['email'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      accountType:
          AccountType.fromId(map['accountType'] as String?) ??
              AccountType.customer,
      city: map['city'] as String? ?? '',
      district: map['district'] as String? ?? '',
      region: map['region'] as String? ?? '',
      latitude: (location?['lat'] as num?)?.toDouble(),
      longitude: (location?['lng'] as num?)?.toDouble(),
    );
  }
}
