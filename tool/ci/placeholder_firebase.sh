#!/usr/bin/env bash
# ملفات إعداد Firebase وهمية لبناء التطبيق في CI فقط (الحقيقية خارج المستودع).
# لا يكتب فوق ملف موجود.
set -euo pipefail
cd "$(dirname "$0")/../.."

opts=lib/firebase_options.dart
[ -e "$opts" ] || cat > "$opts" <<'DART'
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static const FirebaseOptions currentPlatform = FirebaseOptions(
    apiKey: 'placeholder',
    appId: '1:000000000000:android:0000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-maak',
    storageBucket: 'demo-maak.appspot.com',
  );
}
DART

json=android/app/google-services.json
[ -e "$json" ] || cat > "$json" <<'JSON'
{
  "project_info": {
    "project_number": "000000000000",
    "project_id": "demo-maak",
    "storage_bucket": "demo-maak.appspot.com"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:000000000000:android:0000000000000000",
        "android_client_info": {"package_name": "com.maak.maak"}
      },
      "oauth_client": [],
      "api_key": [{"current_key": "placeholder"}],
      "services": {"appinvite_service": {"other_platform_oauth_client": []}}
    }
  ],
  "configuration_version": "1"
}
JSON
