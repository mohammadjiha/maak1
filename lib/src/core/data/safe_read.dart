/// قراءة متسامحة لحقول وثائق Firestore.
///
/// الوثائق يكتبها أكثر من طرف (عميل، محطة، مندوب، نسخ قديمة من التطبيق)،
/// فقد يصل حقل بنوع غير متوقَّع. التحويل الصريح (`as String?`) يرمي عندها
/// استثناءً يُسقط القائمة كلها بسبب وثيقة واحدة؛ هنا يُعامل الحقل ذو النوع
/// الخاطئ كأنه غير موجود، فتبقى بقية الوثائق ظاهرة.
library;

/// القيمة إن كانت من النوع [T]، وإلا null.
T? readAs<T extends Object>(Object? value) => value is T ? value : null;

/// رقم صالح للحساب، أو null (يستبعد NaN وInfinity: تحويلهما لعدد صحيح يرمي).
num? readNum(Object? value) => value is num && value.isFinite ? value : null;

/// خريطة بمفاتيح نصية، أو null.
Map<String, dynamic>? readMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is! Map) return null;
  return {
    for (final e in value.entries)
      if (e.key is String) e.key as String: e.value,
  };
}

/// الخرائط داخل قائمة؛ ما عداها يُتجاهل، وغير القائمة = فارغة.
List<Map<String, dynamic>> readMaps(Object? value) => [
      if (value is List)
        for (final e in value) ?readMap(e),
    ];
