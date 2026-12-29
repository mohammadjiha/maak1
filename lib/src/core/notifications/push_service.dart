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

/// مسار المحادثة المفتوحة على الشاشة الآن (تضبطه شاشة المحادثة): رسالتها
/// الجديدة تظهر أمام المستخدم، فلا داعي لإشعار فوقها.
String? openChatThread;

/// إشعارات الدفع (FCM): إذن، استقبال في المقدمة، وحفظ توكن الجهاز في
/// وثيقة المستخدم ليستهدفه الخادم عند وصول طلب أو تغيّر حالته.
class PushService {
  PushService(this._notifications);

  final NotificationsService _notifications;
  late final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final _opened = StreamController<String>.broadcast();

  /// المستخدم الذي يحمل توكنَ هذا الجهاز الآن، واشتراك تجديد التوكن له.
  String? _uid;
  bool _admin = false;
  StreamSubscription<String>? _refreshSub;

  /// حمولة إشعار خادم ضغطه المستخدم (انظر [payloadOf]) لفتح الشاشة المعنية
  /// (ضغطات الإشعارات المحلية في [NotificationsService.taps]).
  Stream<String> get openedPayloads => _opened.stream;

  /// يحوّل بيانات رسالة الخادم إلى حمولة فتح شاشة، أو null:
  /// - `ticket:<id>` محادثة دعم.
  /// - `order:<orderId>` تفاصيل الطلب.
  /// - `orderChat:<orderId>` محادثة الطلب.
  /// - `stationChat:<stationId>:<customerId>:<الاسم>` محادثة عامة مع محطة.
  /// - `admin:<القسم>:<المعرّف>` قسم في لوحة المشرف (توثيق، مدفوعات، بلاغات).
  static String? payloadOf(Map<String, dynamic> data) {
    String s(String key) {
      final v = data[key];
      return v is String ? v : '';
    }

    String? one(String prefix, String id) =>
        id.isEmpty ? null : '$prefix:$id';

    return switch (s('type')) {
      'ticket' => one('ticket', s('ticketId')),
      'order' => one('order', s('orderId')),
      'orderChat' => one('orderChat', s('orderId')),
      'admin' when s('section').isNotEmpty =>
        'admin:${s('section')}:${s('id')}',
      'stationChat' when s('stationId').isNotEmpty &&
              s('customerId').isNotEmpty =>
        'stationChat:${s('stationId')}:${s('customerId')}:${s('name')}',
      _ => null,
    };
  }

  Future<void> init() async {
    try {
      await _messaging.requestPermission();

      // في المقدمة لا يعرض النظام رسالة FCM، فنقرّر هنا ما يُعرض محلياً.
      FirebaseMessaging.onMessage.listen((message) {
        final notification = message.notification;
        if (notification == null || !_shouldShowInForeground(message.data)) {
          return;
        }
        _notifications.show(
          id: (message.messageId ?? '${message.hashCode}').hashCode &
              0x7fffffff,
          title: notification.title ?? 'غيث',
          body: notification.body ?? '',
          payload: payloadOf(message.data),
        );
      });

      // الضغط على إشعار والتطبيق بالخلفية، أو فتحه من إشعار وهو مغلق.
      void opened(RemoteMessage m) {
        final p = payloadOf(m.data);
        if (p != null) _opened.add(p);
      }

      FirebaseMessaging.onMessageOpenedApp.listen(opened);
      final initial = await _messaging.getInitialMessage();
      if (initial != null) opened(initial);
    } catch (error) {
      debugPrint('تعذّرت تهيئة FCM: $error');
    }
  }

  bool _shouldShowInForeground(Map<String, dynamic> data) {
    // رسالة لحساب آخر سجّل الخروج من هذا الجهاز: لا تخصّ المستخدم الحالي.
    final to = data['uid'];
    if (to is String && to.isNotEmpty && to != _uid) return false;
    // رسالة للمشرفين وصلت جهازاً لم يعد عليه مشرف.
    if (data['admin'] == '1' && !_admin) return false;
    // أحداث الطلبات والدعم يعرضها مستمعو التطبيق (OwnerAlertsListener
    // وCustomerAlertsListener وSupportAlertsListener) ويسجّلونها في مركز
    // التنبيهات؛ عرضها هنا أيضاً كان يُظهر كل إشعار مرتين. رسائل المشرف
    // (بلا uid) تبقى لأن لوحته لا تملك مستمعاً لها.
    final type = data['type'];
    if ((type == 'order' || type == 'ticket') && to is String) return false;
    // المحادثة المفتوحة أمامه تعرض الرسالة بنفسها.
    final thread = data['thread'];
    if (thread is String && thread == openChatThread) return false;
    return true;
  }

  /// يحفظ توكن الجهاز ضمن users/{uid}.fcmTokens، ويتابع تجديده لهذا المستخدم
  /// وحده (اشتراك واحد، يُستبدل عند تبديل الحساب).
  Future<void> saveTokenForUser(String uid) async {
    _uid = uid;
    _admin = false; // يعيده saveTokenForAdmin إن كان الحساب مشرفاً.
    await _refreshSub?.cancel();
    _refreshSub = _messaging.onTokenRefresh.listen((t) {
      final uid = _uid;
      if (uid == null) return;
      void failed(Object error) =>
          debugPrint('تعذّر حفظ توكن FCM المجدَّد: $error');
      _store(uid, t).catchError(failed);
      if (_admin) _storeAdmin(uid, t).catchError(failed);
    });
    final token = await _tokenWithRetry();
    // خرج أو بدّل الحساب أثناء الانتظار: لا نربط الجهاز بحساب لم يعد عليه.
    if (token == null || _uid != uid) return;
    try {
      await _store(uid, token);
    } catch (error) {
      debugPrint('تعذّر حفظ توكن FCM: $error');
    }
  }

  /// على آيفون لا يجهز توكن FCM إلا بعد أن تعطي Apple الجهاز رمز APNs، وهذا
  /// قد يتأخر ثوانيَ بعد أول تشغيل أو بعد السماح بالإشعارات على تلفون جديد.
  /// بدون إعادة المحاولة يبقى الجهاز الجديد بلا إشعارات حتى يعيد فتح التطبيق.
  Future<String?> _tokenWithRetry() async {
    const delays = [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
    ];
    for (var attempt = 0; ; attempt++) {
      try {
        final token = await _messaging.getToken();
        if (token != null) return token;
      } catch (error) {
        debugPrint('توكن FCM غير جاهز بعد (محاولة ${attempt + 1}): $error');
      }
      if (attempt >= delays.length || _uid == null) return null;
      await Future<void>.delayed(delays[attempt]);
    }
  }

  /// توكن جهاز المشرف في adminTokens/{uid} (ليس في users حتى لا يظهر
  /// المشرف كمستخدم)، لتصله رسائل الدعم الجديدة عبر دالة الخادم.
  Future<void> saveTokenForAdmin(String uid) async {
    _uid = uid;
    _admin = true;
    try {
      final token = await _tokenWithRetry();
      if (token == null || _uid != uid) return;
      await _storeAdmin(uid, token);
    } catch (error) {
      debugPrint('تعذّر حفظ توكن المشرف: $error');
    }
  }

  /// قبل تسجيل الخروج (أو عند إيقاف الإشعارات): يفصل الجهاز عن الحساب، فلا
  /// تصل إشعاراته لمن يستخدم الجهاز بعده. نحذف التوكن من ملفه، ثم نُبطله
  /// نهائياً لدى FCM — فحتى لو فشل الحذف (بلا إنترنت) يصبح التوكن القديم
  /// ميتاً ويُنظّفه الخادم عند أول إرسال.
  Future<void> forgetDevice() async {
    final uid = _uid;
    final admin = _admin;
    _uid = null;
    _admin = false;
    await _refreshSub?.cancel();
    _refreshSub = null;
    if (uid == null) return;
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        final db = FirebaseFirestore.instance;
        await Future.wait([
          db.collection('users').doc(uid).update({
            'fcmTokens': FieldValue.arrayRemove([token]),
          }),
          if (admin)
            db.collection('adminTokens').doc(uid).update({
              'fcmTokens': FieldValue.arrayRemove([token]),
            }),
        ]).timeout(const Duration(seconds: 4));
      }
    } catch (error) {
      debugPrint('تعذّر حذف توكن الجهاز من الحساب: $error');
    }
    try {
      await _messaging.deleteToken().timeout(const Duration(seconds: 4));
    } catch (error) {
      debugPrint('تعذّر إبطال توكن FCM: $error');
    }
  }

  /// تحديث لملف موجود فقط، لا `set(merge)`: الأخير على حساب جديد يُظهر محلياً
  /// ملفاً ناقصاً بلا نوع حساب إلى أن يرفضه الخادم، فكان حساب المحطة الجديد
  /// يُقرأ «عميل» ويُنشأ كذلك.
  Future<void> _store(String uid, String token) {
    return FirebaseFirestore.instance.collection('users').doc(uid).update({
      'fcmTokens': FieldValue.arrayUnion([token]),
    });
  }

  Future<void> _storeAdmin(String uid, String token) {
    return FirebaseFirestore.instance.collection('adminTokens').doc(uid).set(
      {'fcmTokens': FieldValue.arrayUnion([token])},
      SetOptions(merge: true),
    );
  }
}

final pushServiceProvider = Provider<PushService>(
  (ref) => PushService(ref.watch(notificationsServiceProvider)),
);
