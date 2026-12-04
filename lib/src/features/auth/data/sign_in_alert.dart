import 'package:cloud_functions/cloud_functions.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// يطلب من الخادم إيميل «تسجيل دخول إلى حسابك» بعد كل دخول ناجح، مع وصف
/// الجهاز (الموديل والنظام). الخادم يقرّر لمين يبعت ويمنع التكرار لنفس الدخول.
class SignInAlert {
  SignInAlert({FirebaseFunctions? functions, DeviceInfoPlugin? deviceInfo})
      : _functions = functions ?? FirebaseFunctions.instance,
        _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  final FirebaseFunctions _functions;
  final DeviceInfoPlugin _deviceInfo;

  /// لا يرمي أبداً: فشل التنبيه ما لازم يوقف الدخول نفسه.
  Future<void> notify() async {
    try {
      await _functions
          .httpsCallable('notifySignIn')
          .call<Object?>({'device': await describeDevice()});
    } catch (e) {
      debugPrint('تعذّر طلب إيميل تنبيه الدخول: $e');
    }
  }

  /// {platform, model, os} لهذا الجهاز؛ الحقول الناقصة تُترك فارغة.
  Future<Map<String, String>> describeDevice() async {
    if (kIsWeb) return {'platform': 'web'};
    try {
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final a = await _deviceInfo.androidInfo;
          return {
            'platform': 'android',
            'model': _withBrand(a.manufacturer, a.model),
            'os': 'Android ${a.version.release}',
          };
        case TargetPlatform.iOS:
          final i = await _deviceInfo.iosInfo;
          return {
            'platform': 'ios',
            'model': i.modelName.isNotEmpty ? i.modelName : i.model,
            'os': '${i.systemName} ${i.systemVersion}',
          };
        default:
          return {'platform': defaultTargetPlatform.name};
      }
    } catch (_) {
      return {'platform': defaultTargetPlatform.name};
    }
  }

  /// «Samsung SM-S918B» بدل «samsung SM-S918B»، بلا تكرار الشركة إن كانت في الموديل.
  static String _withBrand(String brand, String model) {
    if (brand.isEmpty) return model;
    if (model.toLowerCase().startsWith(brand.toLowerCase())) return model;
    final b = brand[0].toUpperCase() + brand.substring(1);
    return '$b $model';
  }
}
