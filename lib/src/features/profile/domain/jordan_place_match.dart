import 'jordan_places.dart';

/// مطابقة أسماء المحافظات/الألوية/المناطق المكتوبة يدوياً (بيانات قديمة) مع
/// القوائم الرسمية، فيتوحّد الاسم نفسه في كل التطبيق: العميل وصاحب المحطة
/// والمشرف ولوحة الويب.

/// أسماء سابقة أو شائعة للمحافظات ← الاسم الرسمي في القوائم.
const _governorateAliases = {
  'عمان': 'العاصمة',
  'محافظه العاصمه': 'العاصمة',
  'السلط': 'البلقاء',
  'اربد': 'إربد',
};

/// يوحّد النص العربي للمقارنة: يحذف التشكيل والتطويل، ويوحّد الألف والتاء
/// المربوطة والألف المقصورة والمسافات.
String normalizeArabicPlace(String s) => s
    .trim()
    .replaceAll(RegExp('[ً-ْٰـ]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'^(محافظه|لواء)\s+'), '')
    .replaceAll(RegExp(r'\s+'), ' ');

/// يعيد الخيار المطابق لـ[raw] من [options] (تطابقاً تاماً أو بعد التوحيد).
String? matchPlace(String? raw, Iterable<String> options) {
  if (raw == null || raw.trim().isEmpty) return null;
  final t = raw.trim();
  for (final o in options) {
    if (o == t) return o;
  }
  final n = normalizeArabicPlace(t);
  for (final o in options) {
    if (normalizeArabicPlace(o) == n) return o;
  }
  return null;
}

/// يحوّل (محافظة، لواء، منطقة) كما خُزّنت — ولو مكتوبة يدوياً — إلى أسماء
/// القوائم الرسمية. ما لا يطابق يعود null ليختاره المستخدم من القائمة.
/// إن عُرفت المنطقة دون اللواء نستنتج اللواء الذي يحتويها.
({String? city, String? district, String? region}) resolveJordanPlace(
  String? city,
  String? district,
  String? region,
) {
  var gov = matchPlace(city, jordanGovernorates);
  if (gov == null && city != null) {
    final alias = _governorateAliases[normalizeArabicPlace(city)];
    if (alias != null && jordanPlaces.containsKey(alias)) gov = alias;
  }
  if (gov == null) return (city: null, district: null, region: null);

  final districts = jordanPlaces[gov]!;
  var dist = matchPlace(district, districts.keys);
  String? reg;
  if (dist != null) {
    reg = matchPlace(region, districts[dist]!);
  } else {
    // اللواء غير معروف: نبحث عن المنطقة في كل ألوية المحافظة.
    for (final entry in districts.entries) {
      final hit = matchPlace(region, entry.value);
      if (hit != null) {
        dist = entry.key;
        reg = hit;
        break;
      }
    }
  }
  return (city: gov, district: dist, region: reg);
}

/// العنوان مكتوباً من الأدق للأعم، مع حذف الفارغ والمكرّر.
String joinPlaceParts(Iterable<String> parts) {
  final seen = <String>{};
  return parts
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty && seen.add(normalizeArabicPlace(p)))
      .join('، ');
}
