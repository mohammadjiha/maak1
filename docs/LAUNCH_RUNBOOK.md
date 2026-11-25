# دليل الإطلاق والطوارئ لتطبيق غيث

هاد الدليل بيغطي الخطوات اللي ما بتنعمل بالكود: إعدادات في لوحة Firebase و Google Cloud،
وشو نعمل لو صار خطأ بعد النشر.

## 1. مفاتيح الـ API

- **مفتاح Firebase** (`AIza...` في `admin.html` وملفات الإعداد) عام بطبيعته، والحماية الحقيقية
  هي قواعد Firestore و Storage و App Check. بس لازم يتقيّد:
  Google Cloud Console ← APIs & Services ← Credentials ← المفتاح:
  - مفتاح الويب: قيّده بـ HTTP referrers (دومين لوحة الأدمن فقط).
  - مفتاح أندرويد: قيّده بـ Android apps (اسم الحزمة + بصمة SHA-1).
  - مفتاح iOS: قيّده بـ iOS apps (Bundle ID).
  - وبكل واحد: قيّد الـ APIs المسموحة باللي بيستعمله التطبيق فقط.
- **مفتاح الخرائط/البحث عن العناوين** (`GEOCODING_API_KEY`) بينبعت مع التطبيق فبيقدر أي حد يطلّعه
  من ملف الـ APK. حط له حد يومي من لوحة مزوّد الخدمة (LocationIQ/MapTiler).
- **ممنوع** أي مفتاح سرّي (حساب خدمة، مفتاح دفع) داخل التطبيق أو `admin.html`. مكانها الدوال
  السحابية فقط (Secret Manager). ملف `.gitignore` بيمنع رفع `service-account.json` و `key.properties`.

## 2. App Check (حماية من السكربتات)

التطبيق صار يبعت إثبات App Check مع كل طلب. الخطوات:

1. Firebase Console ← App Check ← سجّل تطبيق أندرويد بـ **Play Integrity** (بدها بصمة SHA-256
   من Play Console ← App integrity)، وتطبيق iOS بـ **App Attest**.
2. للتجربة من جهاز تطوير: شغّل نسخة debug، وانسخ «debug token» من الـ logcat/Xcode وأضفه
   في App Check ← Manage debug tokens.
3. خلّيه على وضع **المراقبة** أسبوع أو أسبوعين، وتابع نسبة الطلبات الموثّقة.
4. لما تصير النسبة قريبة من 100% (يعني أغلب المستخدمين حدّثوا التطبيق)، فعّل **Enforce** لـ
   Firestore و Storage. قبل هيك النسخ القديمة رح تنرفض.

> لوحة الأدمن على الويب ما بتستعمل App Check حالياً. قبل ما تفعّل الإلزام لازم نضيف لها
> reCAPTCHA Enterprise، أو تنرفض طلباتها.

## 3. حد الطلبات (rate limit)

- تسجيل الدخول والـ SMS: Firebase Auth عنده حدود جاهزة. تأكد من Authentication ← Settings ←
  SMS region policy إن الدول المسموحة الأردن (وأي دولة بتحتاجها) فقط، عشان ما ينسرق رصيد SMS.
- الطلبات: الدالة `onNewOrder` بتلغي أي طلب جديد لو العميل عنده أكثر من 3 طلبات بانتظار
  الرد، أو عمل أكثر من 5 طلبات خلال 10 دقائق. العميل بيوصله إشعار بالسبب، والمحطة ما بتنزعج.
  الأرقام بأول `functions/index.js`.

## 4. حد الصرف (spend limit)

- الدوال محدودة بـ 10 نسخ كحد أعلى (`maxInstances`)، فما في انفجار بالتكلفة من دالة وحدة.
- اعمل **تنبيه ميزانية**: Google Cloud Console ← Billing ← Budgets & alerts ← Create budget،
  مثلاً 20 دولار شهرياً مع تنبيه عند 50% و 90% و 100%. أو من سطر الأوامر:

  ```bash
  gcloud billing budgets create --billing-account=BILLING_ACCOUNT_ID \
    --display-name="غيث شهري" --budget-amount=20USD \
    --filter-projects=projects/maak-app-4f605 \
    --threshold-rule=percent=0.5 --threshold-rule=percent=0.9 --threshold-rule=percent=1.0
  ```

  التنبيه ما بيوقف الصرف لحاله، بيبعتلك إيميل. راقبه.

## 5. النسخ الاحتياطي

شغّل مرة وحدة: `bash tool/setup_backups.sh`. بيعمل نسخة يومية (7 أيام) وأسبوعية (14 أسبوع)،
وبيفعّل الاسترجاع لأي لحظة خلال آخر 7 أيام، وبيمنع حذف قاعدة البيانات بالغلط.

ملفات Storage (صور، هويات): Cloud Storage فيه «soft delete» افتراضياً 7 أيام. تأكد إنه مفعّل
من Cloud Console ← Cloud Storage ← البكت ← Protection.

### جرّب الاسترجاع (مرة قبل الإطلاق، وكل كم شهر)

نسخة ما جرّبت ترجعها مش نسخة. الاسترجاع بيصير لقاعدة بيانات **جديدة** فما بيلمس الأصلية:

```bash
# 1. اعرض النسخ المتوفرة
gcloud firestore backups list --project=maak-app-4f605 --format="table(name,snapshotTime,state)"

# 2. استرجع آخر نسخة لقاعدة بيانات تجربة
gcloud firestore databases restore --project=maak-app-4f605 \
  --source-backup=projects/maak-app-4f605/locations/LOCATION/backups/BACKUP_ID \
  --destination-database=restore-test

# 3. افتح restore-test من Firebase Console وتأكد إن الطلبات والمحطات موجودة.

# 4. احذف قاعدة التجربة
gcloud firestore databases delete --project=maak-app-4f605 --database=restore-test
```

## 6. تتبّع الأعطال

- التطبيق صار يبعت أي خطأ غير ملتقط لـ **Firebase Crashlytics** (بنسخ الإصدار فقط، مش debug).
  تابعها من Firebase Console ← Crashlytics، وفعّل تنبيهات الإيميل للأعطال الجديدة.
- (اختياري) لو بدك تفاصيل أعطال الكود الأصلي (NDK) أو بتعمل obfuscate للنسخة، أضف إضافة Gradle
  `com.google.firebase.crashlytics` لـ `android/settings.gradle.kts` و `android/app/build.gradle.kts`.
- أخطاء الدوال السحابية: Google Cloud Console ← Error Reporting. فعّل له تنبيه.

## 7. خطة الرجوع (rollback)

قبل كل نشر اعمل tag بالإصدار: `git tag v1.2.0 && git push origin v1.2.0`.

| شو انكسر | كيف ترجع |
|---|---|
| قواعد Firestore/Storage | Firebase Console ← Firestore ← Rules ← التاريخ ← اختار النسخة السابقة ← Publish. أو: `git checkout v1.1.0 -- firestore.rules storage.rules && firebase deploy --only firestore:rules,storage` |
| الدوال السحابية | `git checkout v1.1.0 -- functions && cd functions && npm ci && cd .. && firebase deploy --only functions` ثم `git checkout HEAD -- functions` |
| التطبيق على Google Play | انشر بـ **Staged rollout** (مثلاً 10% أول يوم). لو طلعت أعطال بـ Crashlytics: Play Console ← Release ← **Halt rollout**، وارفع نسخة برقم build أعلى من الكود القديم |
| التطبيق على App Store | Phased release وبتقدر توقفه (Pause). الرجوع = نسخة جديدة من الكود القديم |
| بيانات انحذفت أو تخرّبت | الاسترجاع لأي لحظة (PITR) أو من آخر نسخة، بالقسم 5 |
