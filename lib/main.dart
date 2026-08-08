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
  final prefs = await SharedPreferences.getInstance();

  // تهيئة الإشعارات المحلية (تُتجاهل بهدوء على المنصّات غير المدعومة).
  final notifications = NotificationsService();
  await notifications.init();

  // إن تعذّرت التهيئة نكمل بوضع التطوير بدل أن يتوقف التطبيق عن العمل.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
  } catch (error) {
    debugPrint('تعذّرت تهيئة Firebase: $error');
  }

  // إشعارات الدفع (FCM) — على الجوال فقط (لوحة الأدمن على الويب لا تحتاجها).
  PushService? push;
  if (firebaseReady && !kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    push = PushService(notifications);
    await push.init();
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
}
