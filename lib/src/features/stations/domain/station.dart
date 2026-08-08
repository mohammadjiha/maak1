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
    this.logoUrl = '',
    this.description = '',
    this.opensAt = '',
    this.closesAt = '',
    this.phone = '',
    this.ownerId = '',
    this.blocked = false,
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

  /// شعار المحطة.
  final String logoUrl;

  /// نبذة تعريفية تظهر للعميل.
  final String description;

  /// ساعات العمل بصيغة 24 ساعة، مثل 08:00 و 22:00.
  final String opensAt;
  final String closesAt;
  final String phone;

  /// معرّف المستخدم الذي يملك المحطة ويدير طلباتها.
  final String ownerId;

  /// محظورة من الإدارة — تُخفى عن العملاء.
  final bool blocked;

  bool get hasWorkingHours => opensAt.isNotEmpty && closesAt.isNotEmpty;

  /// حُدّد للمحطة موقع دقيق على الخريطة.
  bool get hasLocation => latitude != 0 && longitude != 0;

  /// اكتملت البيانات الإلزامية التي تظهر للعميل.
  bool get isInfoComplete =>
      name.trim().isNotEmpty &&
      city.trim().isNotEmpty &&
      region.trim().isNotEmpty &&
      phone.trim().isNotEmpty &&
      hasWorkingHours &&
      hasLocation &&
      etaMinFrom > 0 &&
      etaMinTo > 0;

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
      logoUrl: map['logoUrl'] as String? ?? '',
      description: map['description'] as String? ?? '',
      opensAt: map['opensAt'] as String? ?? '',
      closesAt: map['closesAt'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      ownerId: map['ownerId'] as String? ?? '',
      blocked: map['blocked'] as bool? ?? false,
    );
  }

  /// خريطة للحفظ في Firestore (تُستخدم مع merge لتحديث بيانات المحطة).
  Map<String, dynamic> toMap() => {
        'name': name,
        'city': city,
        'region': region,
        'location': {'lat': latitude, 'lng': longitude},
        'rating': rating,
        'ratingCount': ratingCount,
        'deliveryFee': deliveryFee,
        'minOrderGallons': minOrderGallons,
        'etaMinFrom': etaMinFrom,
        'etaMinTo': etaMinTo,
        'isOpen': isOpen,
        'isVerified': isVerified,
        'imageUrl': imageUrl,
        'logoUrl': logoUrl,
        'description': description,
        'opensAt': opensAt,
        'closesAt': closesAt,
        'phone': phone,
        'ownerId': ownerId,
        'blocked': blocked,
      };

  Station copyWith({
    String? name,
    String? city,
    String? region,
    double? latitude,
    double? longitude,
    double? rating,
    int? ratingCount,
    double? deliveryFee,
    int? minOrderGallons,
    int? etaMinFrom,
    int? etaMinTo,
    bool? isOpen,
    String? imageUrl,
    String? logoUrl,
    String? description,
    String? opensAt,
    String? closesAt,
    String? phone,
    bool? blocked,
  }) {
    return Station(
      id: id,
      name: name ?? this.name,
      city: city ?? this.city,
      region: region ?? this.region,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      rating: rating ?? this.rating,
      ratingCount: ratingCount ?? this.ratingCount,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      minOrderGallons: minOrderGallons ?? this.minOrderGallons,
      etaMinFrom: etaMinFrom ?? this.etaMinFrom,
      etaMinTo: etaMinTo ?? this.etaMinTo,
      isOpen: isOpen ?? this.isOpen,
      isVerified: isVerified,
      imageUrl: imageUrl ?? this.imageUrl,
      logoUrl: logoUrl ?? this.logoUrl,
      description: description ?? this.description,
      opensAt: opensAt ?? this.opensAt,
      closesAt: closesAt ?? this.closesAt,
      phone: phone ?? this.phone,
      ownerId: ownerId,
      blocked: blocked ?? this.blocked,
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
