/// إعدادات مزوّدي الخرائط في مكان واحد.
///
/// القيم الافتراضية تستخدم خوادم OpenStreetMap العامة المجانية، وهي مناسبة
/// للتطوير والتجربة فقط: سياسات OSRM التجريبي و Nominatim العام تمنع
/// الاستخدام التجاري الكثيف. قبل الإطلاق مرّر خوادمك (مستضافة ذاتياً أو
/// مزوّد مدفوع متوافق) عند البناء دون تعديل الكود:
///
/// ```
/// flutter build appbundle \
///   --dart-define=MAP_TILE_URL=https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=KEY \
///   --dart-define=MAP_ATTRIBUTION="© MapTiler © OpenStreetMap contributors" \
///   --dart-define=ROUTING_BASE_URL=https://osrm.example.com \
///   --dart-define=GEOCODING_BASE_URL=https://us1.locationiq.com/v1 \
///   --dart-define=GEOCODING_API_KEY=KEY
/// ```
class MapConfig {
  const MapConfig._();

  /// قالب رابط بلاطات الخريطة ({z}/{x}/{y} و {r} اختياري للشاشات عالية الدقة).
  ///
  /// الافتراضي بلاطات OpenStreetMap القياسية: مجانية بلا مفتاح، وأغنى خريطة
  /// مجانية بالتفاصيل (أسماء الشوارع بالعربية، المحلات، المساجد، المدارس،
  /// أرقام المباني). CARTO صار يطلب مفتاح API فلم يعد خياراً مجانياً.
  /// سياسة OSM تطلب معرّف تطبيق صحيحاً (userAgentPackageName) والإسناد، وتمنع
  /// الضغط الكثيف؛ عند كبر الاستخدام مرّر مزوّداً بمفتاح عبر MAP_TILE_URL.
  static const tileUrl = String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// تلوين البلاطات بألوان التطبيق (كحلي/أبيض مائل للأزرق). عطّله عند استخدام
  /// مزوّد بنمط جاهز عبر --dart-define=MAP_THEME_TINT=false.
  static const themeTint =
      bool.fromEnvironment('MAP_THEME_TINT', defaultValue: true);

  /// نص الإسناد المطلوب قانونياً لمزوّد البلاطات وبيانات OpenStreetMap.
  static const attribution = String.fromEnvironment(
    'MAP_ATTRIBUTION',
    defaultValue: '© OpenStreetMap contributors',
  );

  /// رابط صفحة حقوق البيانات (يُفتح عند الضغط على الإسناد).
  static const attributionUrl = 'https://www.openstreetmap.org/copyright';

  /// خادم توجيه متوافق مع واجهة OSRM (‏/route/v1/driving/...).
  static const routingBaseUrl = String.fromEnvironment(
    'ROUTING_BASE_URL',
    defaultValue: 'https://router.project-osrm.org',
  );

  /// خادم عكس الترميز الجغرافي متوافق مع واجهة Nominatim (‏/reverse).
  static const geocodingBaseUrl = String.fromEnvironment(
    'GEOCODING_BASE_URL',
    defaultValue: 'https://nominatim.openstreetmap.org',
  );

  /// مفتاح مزوّد العناوين إن لزم (مثل LocationIQ) — يُرسل كمعامل key.
  static const geocodingApiKey = String.fromEnvironment('GEOCODING_API_KEY');

  /// معرّف التطبيق في الطلبات (مطلوب من سياسات خوادم OSM).
  static const userAgent = 'GhaithApp/1.0 (water delivery; support@ghaith.app)';

  /// معرّف الحزمة لطلبات البلاطات.
  static const packageName = 'com.maak.maak';

  /// هل ما زلنا على الخوادم العامة التجريبية؟ (للتنبيه قبل الإطلاق.)
  static bool get usesPublicDemoServers =>
      routingBaseUrl.contains('project-osrm.org') ||
      geocodingBaseUrl.contains('nominatim.openstreetmap.org');
}
