import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/auth/presentation/widgets/otp_input.dart';

Widget _wrap(Widget child) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('لا يفقد أرقاماً عند وصول الرمز دفعة واحدة', (tester) async {
    String? completed;

    await tester.pumpWidget(
      _wrap(
        OtpInput(
          onChanged: (_) {},
          onCompleted: (code) => completed = code,
        ),
      ),
    );

    // اللصق أو القراءة التلقائية للرمز في الخانة الأولى.
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pump();

    expect(completed, '123456');
    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      expect(find.text(digit), findsOneWidget);
    }
  });

  testWidgets('يتجاهل الرموز غير الرقمية في اللصق', (tester) async {
    await tester.pumpWidget(
      _wrap(OtpInput(onChanged: (_) {}, onCompleted: (_) {})),
    );

    await tester.enterText(find.byType(TextField).first, '12ab34cd56');
    await tester.pump();

    expect(
      tester.state<OtpInputState>(find.byType(OtpInput)).value,
      '123456',
    );
  });

  testWidgets('لصق من منتصف الرمز يملأ ما بعده', (tester) async {
    await tester.pumpWidget(
      _wrap(OtpInput(onChanged: (_) {}, onCompleted: (_) {})),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '9');
    await tester.pump();
    await tester.enterText(fields.at(1), '12345');
    await tester.pump();

    expect(
      tester.state<OtpInputState>(find.byType(OtpInput)).value,
      '912345',
    );
  });

  testWidgets('clear يمسح الرمز بالكامل', (tester) async {
    await tester.pumpWidget(
      _wrap(OtpInput(onChanged: (_) {}, onCompleted: (_) {})),
    );

    await tester.enterText(find.byType(TextField).first, '1234');
    await tester.pump();
    tester.state<OtpInputState>(find.byType(OtpInput)).clear();
    await tester.pump();

    expect(tester.state<OtpInputState>(find.byType(OtpInput)).value, isEmpty);
  });
}
