import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat_message.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreChatRepository(FirebaseFirestore.instance);
  }
  return DevChatRepository();
});

/// رسائل طلب معيّن، متابَعة لحظياً.
final orderMessagesProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, orderId) {
  return ref.watch(chatRepositoryProvider).watch(orderId);
});

/// آخر رسالة في محادثة طلب — لمعاينة قائمة الرسائل.
final lastMessageProvider =
    StreamProvider.family<ChatMessage?, String>((ref, orderId) {
  return ref
      .watch(chatRepositoryProvider)
      .watch(orderId)
      .map((list) => list.isEmpty ? null : list.last);
});

/// إرسال رسالة في محادثة طلب.
final sendMessageProvider =
    AsyncNotifierProvider<SendMessageController, void>(
  SendMessageController.new,
);

class SendMessageController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> send({
    required String orderId,
    required ChatRole role,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    final uid = ref.read(authStateProvider).value;
    if (uid == null) return false;

    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      await ref.read(chatRepositoryProvider).send(
            orderId,
            ChatMessage(id: '', senderId: uid, role: role, text: trimmed),
          );
    });
    state = result;
    return !result.hasError;
  }
}
