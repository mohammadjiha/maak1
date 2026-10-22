import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/alerts/application/alerts_providers.dart';
import 'notifications_service.dart';

/// معالج رسائل الخلفية — يجب أن يكون دالة عليا مُعلّمة vm:entry-point.
/// رسائل الإشعارات (notification) تُعرض تلقائياً في الخلفية، فلا نحتاج عملاً
/// إضافياً هنا سوى تسجيلها.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('FCM background message: ${message.messageId}');
}

/// إشعارات الدفع (FCM): إذن، استقبال في المقدمة، وحفظ توكن الجهاز في
/// وثيقة المستخدم ليستهدفه الخادم عند وصول طلب أو تغيّر حالته.
class PushService {
  PushService(this._notifications);

  final NotificationsService _notifications;
  late final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final _opened = StreamController<String>.broadcast();

  /// حمولة إشعار خادم ضغطه المستخدم، مثل `ticket:<id>` لفتح محادثة الدعم
  /// مباشرة (ضغطات الإشعارات المحلية في [NotificationsService.taps]).
  Stream<String> get openedPayloads => _opened.stream;

  /// `ticket:<id>` من بيانات رسالة الخادم (type/ticketId)، أو null.
  static String? payloadOf(RemoteMessage m) {
    final id = m.data['ticketId'];
    return m.data['type'] == 'ticket' && id is String && id.isNotEmpty
        ? 'ticket:$id'
        : null;
  }

  Future<void> init() async {
    try {
      await _messaging.requestPermission();

      // في المقدمة نعرض الرسالة كإشعار محلي (لا تُعرض تلقائياً حينها).
      FirebaseMessaging.onMessage.listen((message) {
        final notification = message.notification;
        if (notification != null) {
          _notifications.show(
            id: message.hashCode & 0x7fffffff,
            title: notification.title ?? 'غيث',
            body: notification.body ?? '',
            payload: payloadOf(message),
          );
        }
      });

      // الضغط على إشعار والتطبيق بالخلفية، أو فتحه من إشعار وهو مغلق.
      void opened(RemoteMessage m) {
        final p = payloadOf(m);
        if (p != null) _opened.add(p);
      }

      FirebaseMessaging.onMessageOpenedApp.listen(opened);
      final initial = await _messaging.getInitialMessage();
      if (initial != null) opened(initial);
    } catch (error) {
      debugPrint('تعذّرت تهيئة FCM: $error');
    }
  }

  /// يحفظ توكن الجهاز ضمن users/{uid}.fcmTokens، ويتابع تجديده.
  Future<void> saveTokenForUser(String uid) async {
    try {
      final token = await _messaging.getToken();
      if (token != null) await _store(uid, token);
      _messaging.onTokenRefresh.listen((t) => _store(uid, t));
    } catch (error) {
      debugPrint('تعذّر حفظ توكن FCM: $error');
    }
  }

  /// توكن جهاز المشرف في adminTokens/{uid} (ليس في users حتى لا يظهر
  /// المشرف كمستخدم)، لتصله رسائل الدعم الجديدة عبر دالة الخادم.
  Future<void> saveTokenForAdmin(String uid) async {
    try {
      final token = await _messaging.getToken();
      if (token == null) return;
      await FirebaseFirestore.instance.collection('adminTokens').doc(uid).set(
        {'fcmTokens': FieldValue.arrayUnion([token])},
        SetOptions(merge: true),
      );
    } catch (error) {
      debugPrint('تعذّر حفظ توكن المشرف: $error');
    }
  }

  Future<void> _store(String uid, String token) {
    return FirebaseFirestore.instance.collection('users').doc(uid).set(
      {
        'fcmTokens': FieldValue.arrayUnion([token]),
      },
      SetOptions(merge: true),
    );
  }
}

final pushServiceProvider = Provider<PushService>(
  (ref) => PushService(ref.watch(notificationsServiceProvider)),
);
