import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'src/app.dart';
import 'src/core/notifications/notifications_service.dart';
import 'src/core/notifications/push_service.dart';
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
/// من الخادم. إن تعذّرت التهيئة نكمل بوضع التطوير بدل أن يتوقف التطبيق.
Future<bool> _initFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (error) {
    debugPrint('تعذّرت تهيئة Firebase: $error');
    return false;
  }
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
