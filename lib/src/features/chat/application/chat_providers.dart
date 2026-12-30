import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseFirestore;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order.dart';
import '../../profile/application/profile_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat_message.dart';

/// مسار رسائل محادثة طلب.
String orderThreadPath(String orderId) => 'orders/$orderId/messages';

/// عنوان محادثة الطلب عند العميل: المحادثة واحدة للطلب، تكتب فيها المحطة
/// ومندوبها المسند (إن وُجد)، فالعنوان يسمّي من سيقرأ رسالته فعلاً.
String customerOrderChatTitle(Order o) {
  final station = 'محطة ${o.stationName}'.trim();
  if (!o.isAssigned) return station;
  final driver = o.assignedDriverName.trim();
  return driver.isEmpty ? '$station والمندوب' : '$station والمندوب $driver';
}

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

/// محادثات العملاء العامة مع محطة صاحب الحساب (من زر «راسل المحطة»).
final ownerStationChatsProvider = StreamProvider<List<StationChat>>((ref) {
  final stationId = ref.watch(ownerStationIdProvider);
  if (stationId == null) return Stream.value(const []);
  return ref.watch(chatRepositoryProvider).watchStationChats(stationId);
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
            // اسم العميل يُحفظ في ملخّص محادثة المحطة لتعرف المحطة من يراسلها.
            customerName: role == ChatRole.customer
                ? ref.read(currentProfileProvider).value?.fullName
                : null,
          );
    });
    state = result;
    return !result.hasError;
  }
}
