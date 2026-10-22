import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// غلاف بسيط حول الإشعارات المحلية: ما تكتشفه مستمعات التطبيق وهو مفتوح،
/// ورسائل FCM التي تصل والتطبيق في المقدمة. والتطبيق بالخلفية أو مغلق يعرض
/// النظام رسائل FCM بنفسه (انظر PushService).
class NotificationsService {
  NotificationsService([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const _channelId = 'maak_orders';
  static const _channelName = 'طلبات غيث';

  bool _ready = false;

  final _taps = StreamController<String>.broadcast();

  /// حمولة الإشعار المحلي الذي ضغطه المستخدم (مثل `ticket:<id>`).
  Stream<String> get taps => _taps.stream;

  /// حمولة الإشعار المحلي الذي فُتح منه التطبيق وهو مغلق، إن وُجد. لا تمرّ
  /// عبر [taps] لأن أحداً لا يستمع لها لحظة الإقلاع.
  Future<String?> launchPayload() async {
    if (!_ready) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return null;
      final payload = details?.notificationResponse?.payload;
      return payload == null || payload.isEmpty ? null : payload;
    } catch (error) {
      debugPrint('تعذّرت قراءة إشعار الإقلاع: $error');
      return null;
    }
  }

  /// تهيئة سريعة بلا أي نافذة إذن، فلا تؤخّر ظهور أول شاشة.
  /// الأذونات تُطلب لاحقاً عبر [requestPermissions].
  Future<void> init() async {
    if (_ready) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (r) {
          final payload = r.payload;
          if (payload != null && payload.isNotEmpty) _taps.add(payload);
        },
      );

      final android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'إشعارات الطلبات والتنبيهات',
          importance: Importance.high,
        ),
      );
      _ready = true;
    } catch (error) {
      // على المنصّات غير المدعومة (كالويب) نتجاهل بهدوء.
      debugPrint('تعذّرت تهيئة الإشعارات: $error');
    }
  }

  /// يطلب إذن الإشعارات (أندرويد 13+ و iOS) — بعد ظهور التطبيق.
  Future<void> requestPermissions() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (error) {
      debugPrint('تعذّر طلب إذن الإشعارات: $error');
    }
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        payload: payload,
      );
    } catch (error) {
      debugPrint('تعذّر عرض الإشعار: $error');
    }
  }
}
