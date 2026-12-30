import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/ui/startup_failure_app.dart';

// GHA-06: نسخة الإصدار لا تكمل ببيانات وهمية إن تعذّرت تهيئة Firebase.
void main() {
  test('وضع التطوير بلا Firebase مسموح في نسخة التطوير فقط', () {
    expect(allowDevModeWithoutFirebase(releaseMode: true), isFalse);
    expect(allowDevModeWithoutFirebase(releaseMode: false), isTrue);
  });

  testWidgets('شاشة الخطأ تعرض الرسالة وتعيد المحاولة', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      StartupFailureApp(
        onRetry: () async {
          calls++;
          return false;
        },
      ),
    );
    expect(find.text('تعذّر الاتصال بالخادم'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.textContaining('ما زال الاتصال متعذّراً'), findsOneWidget);
  });

  testWidgets('خطأ داخل إعادة المحاولة لا يكسر الشاشة', (tester) async {
    await tester.pumpWidget(
      StartupFailureApp(onRetry: () async => throw StateError('x')),
    );
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.textContaining('ما زال الاتصال متعذّراً'), findsOneWidget);
  });
}
