import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// سياسة بثّ موقع المندوب أثناء التوصيل: لحظية بما يكفي ليرى العميل والمحطة
/// المركبة تتحرّك بسلاسة، دون إرهاق البطارية أو فاتورة Firestore.
///
/// - GPS يُقرأ كل ثانية (هو المستهلك الأكبر للبطارية، وكان يعمل بدقّة عالية
///   أصلاً)، والكتابة إلى Firestore مرة في الثانية على الأكثر وفقط إن تحرّك
///   المندوب فعلاً، فالمركبة الواقفة عند إشارة لا تكلّف شيئاً.
/// - نرسل السرعة والاتجاه مع الموقع، فيقدّر المستقبِل أين المركبة «الآن»
///   بدل أن يعرض أين كانت قبل ثانية أو اثنتين.
abstract final class LiveLocationPolicy {
  /// أقصر فاصل بين كتابتين لموقع واحد.
  static const minInterval = Duration(seconds: 1);

  /// أقل حركة (م) تستحق كتابة جديدة؛ أقل منها اهتزاز GPS.
  static const minMoveM = 4.0;

  /// كتابة احتياطية ولو بلا حركة، تُبقي «آخر تحديث» حديثاً عند المستقبِل.
  static const keepAlive = Duration(seconds: 20);

  /// أقصى ما نقدّره للأمام (ث) من آخر موقع معروف قبل أن نتوقّف وننتظر.
  static const maxLead = 2.5;

  /// أقل سرعة (م/ث) نعدّها حركة حقيقية للتقدير للأمام (~5 كم/س).
  static const minSpeed = 1.5;

  /// إعدادات GPS تُبقي البثّ شغّالاً حتى في الخلفية أو والشاشة مقفلة:
  /// أندرويد بخدمة أمامية بإشعار دائم، وiOS بمؤشّر الموقع الأزرق.
  static LocationSettings settings({
    required String notificationTitle,
    required String notificationText,
  }) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: notificationTitle,
          notificationText: notificationText,
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
        activityType: ActivityType.automotiveNavigation,
        allowBackgroundLocationUpdates: true,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 3,
    );
  }

  /// يقدّر موضع المركبة بعد [seconds] ثانية بسرعتها واتجاهها الحاليين.
  /// يعيد [from] كما هو إن كانت واقفة أو لا اتجاه معروفاً.
  static LatLng projectAhead(
    LatLng from, {
    double? speed,
    double? heading,
    required double seconds,
  }) {
    if (speed == null || heading == null || heading < 0) return from;
    if (speed < minSpeed || seconds <= 0) return from;
    final s = seconds > maxLead ? maxLead : seconds;
    return const Distance().offset(from, speed * s, heading);
  }

  /// كم متراً نتقدّم على المسار بعد [seconds] بسرعة [speed].
  static double leadMeters(double? speed, double seconds) {
    if (speed == null || speed < minSpeed || seconds <= 0) return 0;
    return speed * (seconds > maxLead ? maxLead : seconds);
  }
}

/// يقرّر أيّ قراءات GPS تُكتب إلى Firestore (لكل طلب على حدة).
class LiveLocationThrottle {
  LiveLocationThrottle({
    this.minInterval = LiveLocationPolicy.minInterval,
    this.minMoveM = LiveLocationPolicy.minMoveM,
    this.keepAlive = LiveLocationPolicy.keepAlive,
  });

  final Duration minInterval;
  final double minMoveM;
  final Duration keepAlive;

  LatLng? _lastSent;
  DateTime? _lastSentAt;

  /// true إن كانت هذه القراءة تستحق الإرسال (ويسجّلها كآخر مُرسَل).
  bool shouldSend(LatLng pos, DateTime now) {
    final last = _lastSent;
    final at = _lastSentAt;
    var send = true;
    if (last != null && at != null) {
      final elapsed = now.difference(at);
      final moved = const Distance().as(LengthUnit.Meter, last, pos);
      send =
          elapsed >= keepAlive || (elapsed >= minInterval && moved >= minMoveM);
    }
    if (send) {
      _lastSent = pos;
      _lastSentAt = now;
    }
    return send;
  }

  void reset() {
    _lastSent = null;
    _lastSentAt = null;
  }
}
