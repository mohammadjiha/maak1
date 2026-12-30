import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/persistence/local_store.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/chat/application/chat_providers.dart';
import 'package:maak/src/features/chat/domain/chat_message.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/presentation/chat_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('محادثة الطلب: اسم المرسل فوق رسائل الآخرين', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const path = 'orders/o1/messages';
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authStateProvider.overrideWith((_) => Stream.value('c1')),
        chatMessagesProvider(path).overrideWith((_) => Stream.value(const [
              ChatMessage(
                  id: '1', senderId: 'o1', role: ChatRole.owner, text: 'جاهز'),
              ChatMessage(
                  id: '2', senderId: 'd1', role: ChatRole.driver, text: 'قريب'),
              ChatMessage(
                  id: '3', senderId: 'c1', role: ChatRole.customer, text: 'تمام'),
            ])),
      ],
      child: const MaterialApp(
        home: ChatScreen(
            threadPath: path, title: 'محطة S', role: ChatRole.customer),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('المحطة'), findsOneWidget);
    expect(find.text('المندوب'), findsOneWidget);
    // رسالتي بلا اسم فوقها.
    expect(find.text('العميل'), findsNothing);
  });
}
