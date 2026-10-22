import 'package:flutter/foundation.dart';

import '../../profile/domain/jordan_place_match.dart';

/// عنوان توصيل يحفظه العميل.
@immutable
class Address {
  const Address({
    required this.id,
    required this.label,
    required this.city,
    required this.district,
    required this.region,
    this.street = '',
    this.building = '',
    this.floor = '',
    this.apartment = '',
    this.landmark = '',
    this.phone = '',
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  final String id;

  /// اسم يميّزه للمستخدم: المنزل، العمل...
  final String label;

  final String city;
  final String district;
  final String region;
  final String street;
  final String building;
  final String floor;
  final String apartment;

  /// علامة مميزة تساعد السائق: "خلف المسجد".
  final String landmark;

  /// رقم بديل للسائق؛ فارغ يعني استخدام رقم الحساب.
  final String phone;

  final double? latitude;
  final double? longitude;
  final bool isDefault;

  bool get hasCoordinates => latitude != null && longitude != null;

  /// سطر مختصر يُعرض في البطاقات والترويسة.
  String get summary {
    final parts = <String>[
      if (street.isNotEmpty) street,
      if (building.isNotEmpty) 'مبنى $building',
      if (floor.isNotEmpty) 'الطابق $floor',
      if (apartment.isNotEmpty) 'شقة $apartment',
    ];
    final detail = parts.join('، ');
    final area = joinPlaceParts([region, district, city]);
    return [detail, area].where((p) => p.isNotEmpty).join(' — ');
  }

  /// رقم التواصل للمندوب: البديل إن كُتب، وإلا رقم الحساب [accountPhone].
  String contactPhone(String accountPhone) =>
      phone.trim().isNotEmpty ? phone.trim() : accountPhone.trim();

  Address copyWith({bool? isDefault}) => Address(
        id: id,
        label: label,
        city: city,
        district: district,
        region: region,
        street: street,
        building: building,
        floor: floor,
        apartment: apartment,
        landmark: landmark,
        phone: phone,
        latitude: latitude,
        longitude: longitude,
        isDefault: isDefault ?? this.isDefault,
      );

  Map<String, dynamic> toMap() => {
        'label': label,
        'city': city,
        'district': district,
        'region': region,
        'street': street,
        'building': building,
        'floor': floor,
        'apartment': apartment,
        'landmark': landmark,
        'phone': phone,
        if (hasCoordinates) 'location': {'lat': latitude, 'lng': longitude},
        'isDefault': isDefault,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };

  factory Address.fromMap(String id, Map<String, dynamic> map) {
    final location = map['location'] as Map<String, dynamic>?;
    return Address(
      id: id,
      label: map['label'] as String? ?? '',
      city: map['city'] as String? ?? '',
      district: map['district'] as String? ?? '',
      region: map['region'] as String? ?? '',
      street: map['street'] as String? ?? '',
      building: map['building'] as String? ?? '',
      floor: map['floor'] as String? ?? '',
      apartment: map['apartment'] as String? ?? '',
      landmark: map['landmark'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      latitude: (location?['lat'] as num?)?.toDouble(),
      longitude: (location?['lng'] as num?)?.toDouble(),
      isDefault: map['isDefault'] as bool? ?? false,
    );
  }
}
