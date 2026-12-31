import 'package:flutter/foundation.dart';

import '../../profile/domain/jordan_place_match.dart';
import '../../../core/data/safe_read.dart';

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
    final location = readMap(map['location']);
    return Address(
      id: id,
      label: readAs<String>(map['label']) ?? '',
      city: readAs<String>(map['city']) ?? '',
      district: readAs<String>(map['district']) ?? '',
      region: readAs<String>(map['region']) ?? '',
      street: readAs<String>(map['street']) ?? '',
      building: readAs<String>(map['building']) ?? '',
      floor: readAs<String>(map['floor']) ?? '',
      apartment: readAs<String>(map['apartment']) ?? '',
      landmark: readAs<String>(map['landmark']) ?? '',
      phone: readAs<String>(map['phone']) ?? '',
      latitude: readNum(location?['lat'])?.toDouble(),
      longitude: readNum(location?['lng'])?.toDouble(),
      isDefault: readAs<bool>(map['isDefault']) ?? false,
    );
  }
}
