# maak

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## بناء نسخة الإصدار (أصغر وأسرع)

لا تقِس السرعة على نسخة debug: هي أبطأ بكثير من نسخة المستخدم. للتجربة على
جوال حقيقي استعمل `flutter run --release`، وللقياس `flutter run --profile` مع
DevTools.

للرفع على Google Play (حزمة AAB يقسّمها المتجر لكل معالج تلقائياً):

```
flutter build appbundle --release \
  --obfuscate --split-debug-info=build/symbols
```

لملف APK مباشر (للتوزيع خارج المتجر)، ملف منفصل لكل معالج بدل ملف واحد ضخم:

```
flutter build apk --release --split-per-abi \
  --obfuscate --split-debug-info=build/symbols
```

احتفظ بمجلد `build/symbols` لكل إصدار: بدونه لا تُقرأ تقارير الأعطال بعد
التشفير (`flutter symbolize`). R8 وحذف الموارد غير المستخدمة مفعّلان افتراضياً
في نسخة الإصدار.
