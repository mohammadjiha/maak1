import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/time/station_clock.dart';
import '../../profile/domain/jordan_place_match.dart';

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
    this.reviewStatus = '',
    this.reviewNote = '',
    this.ownerEmailVerified = false,
    this.district = '',
    this.address = '',
    this.maxOrderUnits = 0,
    this.minOrderSubtotal = 0,
    this.maxOrderSubtotal = 0,
  });

  final String id;
  final String name;

  /// المحافظة (من القوائم الرسمية، مثل العميل تماماً).
  final String city;

  /// المنطقة/التجمّع داخل اللواء.
  final String region;

  /// اللواء داخل المحافظة.
  final String district;

  /// العنوان التفصيلي كما يكتبه صاحب المحطة: الشارع، رقم المبنى، علامة مميزة.
  final String address;
  final double latitude;
  final double longitude;
  final double rating;
  final int ratingCount;

  /// رسوم التوصيل بالدينار؛ صفر يعني توصيل مجاني.
  final double deliveryFee;

  /// أقل عدد وحدات (مجموع الكميات) في الطلب. الاسم قديم من زمن الجالونات،
  /// ومعناه «أقل عدد وحدات بيع» أياً كان المنتج. 0 = بلا حد.
  final int minOrderGallons;

  /// أقصى عدد وحدات في الطلب الواحد. 0 = بلا حد.
  final int maxOrderUnits;

  /// أقل قيمة منتجات (قبل التوصيل) للطلب بالدينار. 0 = بلا حد.
  final double minOrderSubtotal;

  /// أقصى قيمة منتجات (قبل التوصيل) للطلب بالدينار. 0 = بلا حد.
  final double maxOrderSubtotal;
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

  /// نتيجة مراجعة الإدارة لطلب التوثيق: '' أو need_docs أو rejected أو
  /// approved، مع ملاحظة المشرف. تُقرأ فقط (لا يكتبها التطبيق في toMap).
  final String reviewStatus;
  final String reviewNote;

  /// أكّد صاحب المحطة بريده بالرابط. شرط للتوثيق تفرضه قواعد Firestore.
  final bool ownerEmailVerified;

  bool get hasWorkingHours => opensAt.isNotEmpty && closesAt.isNotEmpty;

  /// هل تستقبل المحطة طلبات في الوقت [t]؟ يجمع بين مفتاح «مفتوحة» الذي
  /// يضبطه صاحبها يدوياً وساعات عملها (بما فيها دوام يعبر منتصف الليل مثل
  /// 18:00 - 02:00). بلا ساعات صالحة نكتفي بالمفتاح اليدوي.
  bool isOpenAt(DateTime t) {
    if (!isOpen) return false;
    final from = _minuteOfDay(opensAt);
    final to = _minuteOfDay(closesAt);
    if (from == null || to == null || from == to) return true;
    final now = t.hour * 60 + t.minute;
    return from < to ? now >= from && now < to : now >= from || now < to;
  }

  /// مفتوحة الآن فعلاً (المفتاح اليدوي + ساعات العمل) — ما يراه العميل.
  /// الساعات بتوقيت الأردن لا بمنطقة الجهاز.
  bool get isOpenNow => isOpenAt(stationWallTime(DateTime.now()));

  /// أغلقها صاحبها يدوياً (لا بسبب ساعات العمل)، فلا نعرف متى تفتح.
  bool get closedManually => !isOpen;

  static int? _minuteOfDay(String hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h > 24 || min > 59) return null;
    return (h * 60 + min) % (24 * 60);
  }

  /// العنوان كاملاً من الأدق للأعم: التفصيلي ← المنطقة ← اللواء ← المحافظة.
  String get fullAddress => joinPlaceParts([address, region, district, city]);

  /// المنطقة والمحافظة فقط (سطر مختصر للبطاقات).
  String get shortAddress => joinPlaceParts([region, city]);

  /// حُدّد للمحطة موقع دقيق على الخريطة.
  bool get hasLocation => latitude != 0 && longitude != 0;

  /// اكتملت البيانات الإلزامية التي تظهر للعميل.
  bool get isInfoComplete =>
      name.trim().isNotEmpty &&
      city.trim().isNotEmpty &&
      district.trim().isNotEmpty &&
      region.trim().isNotEmpty &&
      phone.trim().isNotEmpty &&
      hasWorkingHours &&
      hasLocation &&
      etaMinFrom > 0 &&
      etaMinTo > 0;

  bool get isFreeDelivery => deliveryFee == 0;

  /// يقرأ وثيقة المحطة بلا أن يرمي أبداً: كل المحطات تُقرأ في قائمة واحدة
  /// (الرئيسية والخريطة ولوحة المشرف)، فحقل بنوع خاطئ في وثيقة واحدة لا يجوز
  /// أن يكسر القائمة عند كل العملاء. القيمة بنوع غير متوقع تُعامل كغائبة.
  factory Station.fromMap(String id, Map<String, dynamic> map) {
    final rawLocation = map['location'];
    final location = rawLocation is Map ? rawLocation : const {};
    return Station(
      id: id,
      name: _str(map['name']),
      city: _str(map['city']),
      region: _str(map['region']),
      district: _str(map['district']),
      address: _str(map['address']),
      latitude: _double(location['lat']),
      longitude: _double(location['lng']),
      rating: _double(map['rating']),
      ratingCount: _int(map['ratingCount']),
      deliveryFee: _double(map['deliveryFee']),
      minOrderGallons: _int(map['minOrderGallons']),
      maxOrderUnits: _int(map['maxOrderUnits']),
      minOrderSubtotal: _double(map['minOrderSubtotal']),
      maxOrderSubtotal: _double(map['maxOrderSubtotal']),
      etaMinFrom: _int(map['etaMinFrom']),
      etaMinTo: _int(map['etaMinTo']),
      isOpen: _bool(map['isOpen']),
      isVerified: _bool(map['isVerified']),
      imageUrl: _str(map['imageUrl']),
      logoUrl: _str(map['logoUrl']),
      description: _str(map['description']),
      opensAt: _str(map['opensAt']),
      closesAt: _str(map['closesAt']),
      phone: _str(map['phone']),
      ownerId: _str(map['ownerId']),
      // محطة صاحب حساب محذوف تبقى سجلاً مالياً فقط: تُعامل كمغلقة، فتختفي
      // من القوائم والخريطة والمفضلة ولا يُطلب منها.
      blocked: _bool(map['blocked']) || _bool(map['deleted']),
      reviewStatus: _str(map['reviewStatus']),
      reviewNote: _str(map['reviewNote']),
      ownerEmailVerified: _bool(map['ownerEmailVerified']),
    );
  }

  static String _str(Object? v) => v is String ? v : '';

  static bool _bool(Object? v) => v is bool && v;

  static double _double(Object? v) {
    if (v is! num) return 0;
    final d = v.toDouble();
    return d.isFinite ? d : 0;
  }

  static int _int(Object? v) {
    if (v is! num || !v.isFinite) return 0;
    return v.toInt();
  }

  /// خريطة للحفظ في Firestore (تُستخدم مع merge لتحديث بيانات المحطة).
  Map<String, dynamic> toMap() => {
    'name': name,
    'city': city,
    'region': region,
    'district': district,
    'address': address,
    'location': {'lat': latitude, 'lng': longitude},
    'rating': rating,
    'ratingCount': ratingCount,
    'deliveryFee': deliveryFee,
    'minOrderGallons': minOrderGallons,
    'maxOrderUnits': maxOrderUnits,
    'minOrderSubtotal': minOrderSubtotal,
    'maxOrderSubtotal': maxOrderSubtotal,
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
    String? district,
    String? address,
    double? latitude,
    double? longitude,
    double? rating,
    int? ratingCount,
    double? deliveryFee,
    int? minOrderGallons,
    int? maxOrderUnits,
    double? minOrderSubtotal,
    double? maxOrderSubtotal,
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
      district: district ?? this.district,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      rating: rating ?? this.rating,
      ratingCount: ratingCount ?? this.ratingCount,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      minOrderGallons: minOrderGallons ?? this.minOrderGallons,
      maxOrderUnits: maxOrderUnits ?? this.maxOrderUnits,
      minOrderSubtotal: minOrderSubtotal ?? this.minOrderSubtotal,
      maxOrderSubtotal: maxOrderSubtotal ?? this.maxOrderSubtotal,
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
      reviewStatus: reviewStatus,
      reviewNote: reviewNote,
      ownerEmailVerified: ownerEmailVerified,
    );
  }

  /// المسافة بالكيلومترات عن نقطة، بصيغة هافرساين.
  double distanceKmFrom(double lat, double lng) {
    const earthRadiusKm = 6371.0;
    double toRad(double deg) => deg * math.pi / 180;

    final dLat = toRad(latitude - lat);
    final dLng = toRad(longitude - lng);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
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
  // الترتيب برسوم التوصيل (لا بسعر المياه): المنتجات تختلف أحجامها بين
  // المحطات فلا يوجد «سعر» واحد يُقارن.
  cheapest('توصيل أرخص');

  const StationSort(this.label);

  final String label;
}

/// يرتّب المحطات حسب [sort] مقيسةً من النقطة ([lat], [lng]):
/// - المفتوحة أولاً دائماً: المغلقة لا تستقبل طلبات فلا تتصدّر أي ترتيب.
/// - «الأعلى تقييماً»: عند تساوي التقييم يتقدّم الأكثر تقييمات.
/// - عند التساوي في كل ما سبق يتقدّم الأقرب، فلا يكون الترتيب عشوائياً
///   (مثلاً بين محطات كثيرة توصيلها مجاني).
List<Station> sortStations(
  Iterable<Station> stations,
  StationSort sort,
  double lat,
  double lng,
) {
  final dist = {for (final s in stations) s.id: s.distanceKmFrom(lat, lng)};
  int byDistance(Station a, Station b) => dist[a.id]!.compareTo(dist[b.id]!);
  final open = {for (final s in stations) s.id: s.isOpenNow};

  int byKey(Station a, Station b) => switch (sort) {
    StationSort.nearest => 0,
    StationSort.topRated =>
      b.rating.compareTo(a.rating) != 0
          ? b.rating.compareTo(a.rating)
          : b.ratingCount.compareTo(a.ratingCount),
    StationSort.cheapest => a.deliveryFee.compareTo(b.deliveryFee),
  };

  return stations.toList()..sort((a, b) {
    if (open[a.id] != open[b.id]) return open[a.id]! ? -1 : 1;
    final c = byKey(a, b);
    return c != 0 ? c : byDistance(a, b);
  });
}

/// يوحّد نص البحث: الهمزات والتاء المربوطة والألف المقصورة والتشكيل وحالة
/// الأحرف اللاتينية، فـ«محطه الامل» تجد «محطة الأمل».
String _searchable(String s) => normalizeArabicPlace(
  s.toLowerCase(),
).replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');

/// هل تطابق المحطة نص البحث؟ كل كلمة في [query] يجب أن تظهر في اسم المحطة
/// أو عنوانها، بأي ترتيب («النقاء صويلح» تجد محطة النقاء في صويلح).
bool stationMatchesQuery(Station station, String query) {
  final words = _searchable(query).split(' ').where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final haystack = _searchable('${station.name} ${station.fullAddress}');
  return words.every(haystack.contains);
}
