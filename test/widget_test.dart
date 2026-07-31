import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maak/src/app.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';

void main() {
  testWidgets('يعرض شاشة البداية عند الإقلاع', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const MaakApp(),
      ),
    );

    expect(find.text('جاري التحميل'), findsOneWidget);

    // بعد انتهاء السبلاش تظهر أولى شاشات التعريف.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('اكتشف أقرب محطة مياه'), findsOneWidget);
  });
}
