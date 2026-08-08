import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat_message.dart';

/// مسار رسائل محادثة طلب.
String orderThreadPath(String orderId) => 'orders/$orderId/messages';

/// مسار رسائل محادثة عامة بين عميل ومحطة (غير مرتبطة بطلب).
String stationThreadPath(String stationId, String customerId) =>
    'stations/$stationId/customerChats/$customerId/messages';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreChatRepository(FirebaseFirestore.instance);
  }
  return DevChatRepository();
});

/// رسائل محادثة (طلب أو محطة) متابَعة لحظياً — المفتاح هو مسار الرسائل.
final chatMessagesProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, threadPath) {
  return ref.watch(chatRepositoryProvider).watch(threadPath);
});

/// آخر رسالة في محادثة — لمعاينة قائمة الرسائل.
final lastMessageProvider =
    StreamProvider.family<ChatMessage?, String>((ref, threadPath) {
  return ref
      .watch(chatRepositoryProvider)
      .watch(threadPath)
      .map((list) => list.isEmpty ? null : list.last);
});

/// إرسال رسالة إلى محادثة محدّدة بمسارها.
final sendMessageProvider =
    AsyncNotifierProvider<SendMessageController, void>(
  SendMessageController.new,
);

class SendMessageController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> send({
    required String threadPath,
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
            threadPath,
            ChatMessage(id: '', senderId: uid, role: role, text: trimmed),
          );
    });
    state = result;
    return !result.hasError;
  }
}
