import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/map/map_config.dart';
import '../../profile/domain/jordan_place_match.dart';
import '../../profile/domain/jordan_places.dart';

/// نتيجة عكس الترميز الجغرافي: تفاصيل العنوان المستنبطة من الإحداثيات.
class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    this.governorate,
    this.district,
    this.region,
    this.street = '',
    this.landmark = '',
    this.displayName = '',
  });

  /// محافظة مطابقة لإحدى محافظات الأردن المعروفة (أو null إن تعذّر).
  final String? governorate;

  /// لواء مطابق ضمن المحافظة (أو null).
  final String? district;

  /// منطقة/حي مطابق ضمن اللواء (أو null).
  final String? region;

  final String street;
  final String landmark;
  final String displayName;
}

final geocodingServiceProvider =
    Provider<GeocodingService>((ref) => const GeocodingService());

/// يحوّل الإحداثيات إلى عنوان تفصيلي عبر Nominatim (OpenStreetMap).
class GeocodingService {
  const GeocodingService();

  Future<ReverseGeocodeResult?> reverse(double lat, double lng) async {
    // الخادم من MapConfig (Nominatim العام افتراضياً، أو مزوّد متوافق بمفتاح).
    final uri = Uri.parse('${MapConfig.geocodingBaseUrl}/reverse').replace(
      queryParameters: {
        'format': 'json',
        'lat': '$lat',
        'lon': '$lng',
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': 'ar',
        if (MapConfig.geocodingApiKey.isNotEmpty)
          'key': MapConfig.geocodingApiKey,
      },
    );

    try {
      final res = await http.get(uri, headers: const {
        // مطلوب من سياسة Nominatim: معرّف تطبيق حقيقي.
        'User-Agent': MapConfig.userAgent,
      }).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final addr = (data['address'] as Map?)?.cast<String, dynamic>() ?? {};

      // اسم الولاية من OSM قد يأتي "محافظة العاصمة" فنطابقه بالاحتواء.
      final stateRaw = (addr['state'] ?? addr['region'] ?? '').toString();
      final governorate = _matchGovernorate(stateRaw);

      // الشارع: أقرب حقل طريق متاح.
      final street = (addr['road'] ??
              addr['pedestrian'] ??
              addr['residential'] ??
              addr['neighbourhood'] ??
              '')
          .toString();

      // علامة مميزة مقترحة: الحي أو أقرب معلم.
      final landmark = (addr['suburb'] ??
              addr['neighbourhood'] ??
              addr['quarter'] ??
              addr['city_district'] ??
              '')
          .toString();

      // محاولة مطابقة اللواء والمنطقة داخل المحافظة إن أمكن.
      String? district;
      String? region;
      if (governorate != null) {
        final candidates = <String>[
          (addr['county'] ?? '').toString(),
          (addr['city'] ?? '').toString(),
          (addr['town'] ?? '').toString(),
          (addr['municipality'] ?? '').toString(),
          (addr['suburb'] ?? '').toString(),
          (addr['village'] ?? '').toString(),
          (addr['neighbourhood'] ?? '').toString(),
        ].where((c) => c.isNotEmpty).toList();
        (district, region) = _matchDistrictRegion(governorate, candidates);
      }

      return ReverseGeocodeResult(
        governorate: governorate,
        district: district,
        region: region,
        street: street,
        landmark: landmark,
        displayName: (data['display_name'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// يطابق نص الولاية القادم من OSM بإحدى محافظات الأردن.
  String? _matchGovernorate(String stateRaw) {
    if (stateRaw.isEmpty) return null;
    // الأسماء الشائعة («عمّان»، «محافظة إربد»...) تُطابق بنفس قاموس التطبيق،
    // وإلا بقيت محافظة التسجيل مع دبوس في محافظة أخرى.
    final resolved = resolveJordanPlace(stateRaw, null, null).city;
    if (resolved != null) return resolved;
    for (final gov in jordanGovernorates) {
      if (stateRaw.contains(gov) || gov.contains(stateRaw)) return gov;
    }
    return null;
  }

  /// يبحث عن لواء/منطقة داخل المحافظة تطابق أياً من المرشّحات.
  (String?, String?) _matchDistrictRegion(
      String governorate, List<String> candidates) {
    final districts = jordanPlaces[governorate];
    if (districts == null) return (null, null);

    for (final entry in districts.entries) {
      final district = entry.key;
      for (final c in candidates) {
        if (c.contains(district) || district.contains(c)) {
          // نحاول أيضاً مطابقة المنطقة ضمن هذا اللواء.
          for (final region in entry.value) {
            for (final c2 in candidates) {
              if (c2.contains(region) || region.contains(c2)) {
                return (district, region);
              }
            }
          }
          return (district, null);
        }
      }
      // مطابقة المنطقة مباشرة حتى لو لم يُطابَق اسم اللواء.
      for (final region in entry.value) {
        for (final c in candidates) {
          if (c.contains(region) || region.contains(c)) {
            return (district, region);
          }
        }
      }
    }
    return (null, null);
  }
}
