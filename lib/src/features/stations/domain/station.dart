import 'dart:math' as math;

import 'package:flutter/foundation.dart';

@immutable
class Station {
  const Station({
    required this.id,
    required this.name,
    required this.city,
    required this.region,
    required this.latitude,
    required this.longitude,
    required this.rating,
    required this.ratingCount,
    required this.deliveryFee,
    required this.minOrderGallons,
    required this.etaMinFrom,
    required this.etaMinTo,
    required this.isOpen,
    required this.isVerified,
    this.imageUrl = '',
    this.opensAt = '',
    this.closesAt = '',
    this.phone = '',
  });

  final String id;
  final String name;
  final String city;
  final String region;
  final double latitude;
  final double longitude;
  final double rating;
  final int ratingCount;

  /// رسوم التوصيل بالدينار؛ صفر يعني توصيل مجاني.
  final double deliveryFee;
  final int minOrderGallons;
  final int etaMinFrom;
  final int etaMinTo;
  final bool isOpen;

  /// محطة راجعتها الإدارة.
  final bool isVerified;

  /// صورة الواجهة التي يرفعها صاحب المحطة.
  final String imageUrl;

  /// ساعات العمل بصيغة 24 ساعة، مثل 08:00 و 22:00.
  final String opensAt;
  final String closesAt;
  final String phone;

  bool get hasWorkingHours => opensAt.isNotEmpty && closesAt.isNotEmpty;

  bool get isFreeDelivery => deliveryFee == 0;

  factory Station.fromMap(String id, Map<String, dynamic> map) {
    final location = map['location'] as Map<String, dynamic>?;
    return Station(
      id: id,
      name: map['name'] as String? ?? '',
      city: map['city'] as String? ?? '',
      region: map['region'] as String? ?? '',
      latitude: (location?['lat'] as num?)?.toDouble() ?? 0,
      longitude: (location?['lng'] as num?)?.toDouble() ?? 0,
      rating: (map['rating'] as num?)?.toDouble() ?? 0,
      ratingCount: (map['ratingCount'] as num?)?.toInt() ?? 0,
      deliveryFee: (map['deliveryFee'] as num?)?.toDouble() ?? 0,
      minOrderGallons: (map['minOrderGallons'] as num?)?.toInt() ?? 0,
      etaMinFrom: (map['etaMinFrom'] as num?)?.toInt() ?? 0,
      etaMinTo: (map['etaMinTo'] as num?)?.toInt() ?? 0,
      isOpen: map['isOpen'] as bool? ?? false,
      isVerified: map['isVerified'] as bool? ?? false,
      imageUrl: map['imageUrl'] as String? ?? '',
      opensAt: map['opensAt'] as String? ?? '',
      closesAt: map['closesAt'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
    );
  }

  /// المسافة بالكيلومترات عن نقطة، بصيغة هافرساين.
  double distanceKmFrom(double lat, double lng) {
    const earthRadiusKm = 6371.0;
    double toRad(double deg) => deg * math.pi / 180;

    final dLat = toRad(latitude - lat);
    final dLng = toRad(longitude - lng);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(toRad(lat)) *
            math.cos(toRad(latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return earthRadiusKm * 2 * math.asin(math.sqrt(a));
  }
}

/// ترتيب قائمة المحطات.
enum StationSort {
  nearest('الأقرب'),
  topRated('الأعلى تقييماً'),
  cheapest('الأرخص');

  const StationSort(this.label);

  final String label;
}
