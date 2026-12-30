import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'src/app.dart';
import 'src/core/notifications/notifications_service.dart';
import 'src/core/notifications/push_service.dart';
import 'src/core/ui/startup_failure_app.dart';
import 'src/features/alerts/application/alerts_providers.dart';
import 'src/features/auth/application/auth_providers.dart';
import 'src/features/onboarding/application/onboarding_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // نجهّز الإعدادات والإشعارات المحلية وFirebase بالتوازي بدل التتابع،
  // ولا ننتظر أي نافذة إذن قبل أول شاشة: إقلاع أسرع.
  final notifications = NotificationsService();
  final (prefs, firebaseReady, _) = await (
    SharedPreferences.getInstance(),
    _initFirebase(),
    notifications.init(),
  ).wait;

  // نسخة الإصدار لا تكمل بلا Firebase ببيانات وهمية: شاشة خطأ وإعادة محاولة.
  if (!firebaseReady && !allowDevModeWithoutFirebase()) {
    runApp(StartupFailureApp(onRetry: () async {
      if (!await _initFirebase()) return false;
      _startApp(prefs, notifications, firebaseReady: true);
      return true;
    }));
    return;
  }
  _startApp(prefs, notifications, firebaseReady: firebaseReady);
}

void _startApp(
  SharedPreferences prefs,
  NotificationsService notifications, {
  required bool firebaseReady,
}) {
  // إشعارات الدفع (FCM) — على الجوال فقط (لوحة الأدمن على الويب لا تحتاجها).
  PushService? push;
  if (firebaseReady && !kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    push = PushService(notifications);
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        firebaseReadyProvider.overrideWithValue(firebaseReady),
        notificationsServiceProvider.overrideWithValue(notifications),
        if (push != null) pushServiceProvider.overrideWithValue(push),
      ],
      child: const MaakApp(),
    ),
  );

  // الأذونات بعد ظهور التطبيق، فلا تبقى شاشة الإقلاع معلّقة على نافذة إذن.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await notifications.requestPermissions();
    await push?.init();
  });
}

/// تهيئة Firebase مع كاش محلي دائم: القوائم تظهر فوراً من الجهاز ثم تتحدّث
/// من الخادم. إن تعذّرت التهيئة: وضع التطوير في نسخة التطوير فقط، وشاشة خطأ
/// بإعادة محاولة في نسخة الإصدار (main).
Future<bool> _initFirebase() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (error) {
    debugPrint('تعذّرت تهيئة Firebase: $error');
    return false;
  }
  _initCrashReporting();
  await _initAppCheck();
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 200 * 1024 * 1024,
    );
  } catch (error) {
    debugPrint('تعذّر ضبط كاش Firestore: $error');
  }
  return true;
}

/// تتبّع الأعطال (Crashlytics): أي خطأ غير ملتقط في الواجهة أو في الكود
/// غير المتزامن بيوصل لوحة Firebase مع مكانه، بدل ما نعرف عنه من شكوى عميل.
/// على الويب (لوحة الأدمن) Crashlytics غير مدعوم فنتجاوزه، وبوضع التطوير
/// ما نرسل شيء كي لا تمتلئ اللوحة بأخطاء التجارب.
void _initCrashReporting() {
  if (kIsWeb) return;
  final crashlytics = FirebaseCrashlytics.instance;
  crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode).catchError(
        (Object e) => debugPrint('تعذّر ضبط Crashlytics: $e'),
      );
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    crashlytics.recordFlutterFatalError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };
}

/// App Check: كل طلب لـ Firestore و Storage والدوال بيحمل إثبات إنه جاي من
/// نسخة التطبيق الأصلية (Play Integrity على أندرويد، App Attest على iOS)،
/// مش من سكربت بيستعمل مفاتيح المشروع. ما بيمنع شي لحد ما يتفعّل «الإلزام»
/// من لوحة Firebase، فتفعيله هنا آمن للنسخ الحالية.
Future<void> _initAppCheck() async {
  if (kIsWeb) return;
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
      providerApple: kDebugMode
          ? const AppleDebugProvider()
          : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
  } catch (error) {
    debugPrint('تعذّر تفعيل App Check: $error');
  }
}
