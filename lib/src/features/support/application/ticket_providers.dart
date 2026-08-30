import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../data/ticket_repository.dart';
import '../domain/ticket.dart';

final ticketRepositoryProvider = Provider<TicketRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return TicketRepository(FirebaseFirestore.instance);
});

/// تذاكر العميل الحالي.
final myTicketsProvider = StreamProvider<List<Ticket>>((ref) {
  final repo = ref.watch(ticketRepositoryProvider);
  final uid = ref.watch(authStateProvider).value;
  if (repo == null || uid == null) return Stream.value(const []);
  return repo.watchForCustomer(uid);
});

/// تذاكر محطة صاحب الحساب (موجّهة إليه).
final ownerTicketsProvider = StreamProvider<List<Ticket>>((ref) {
  final repo = ref.watch(ticketRepositoryProvider);
  final uid = ref.watch(authStateProvider).value;
  if (repo == null || uid == null) return Stream.value(const []);
  return repo.watchForOwner(uid);
});

final ticketProvider =
    StreamProvider.family<Ticket?, String>((ref, id) {
  final repo = ref.watch(ticketRepositoryProvider);
  if (repo == null) return Stream.value(null);
  return repo.watchOne(id);
});

final ticketMessagesProvider =
    StreamProvider.family<List<TicketMessage>, String>((ref, id) {
  final repo = ref.watch(ticketRepositoryProvider);
  if (repo == null) return Stream.value(const []);
  return repo.watchMessages(id);
});

/// إنشاء تذكرة جديدة (من العميل).
final createTicketProvider =
    AsyncNotifierProvider<CreateTicketController, void>(
        CreateTicketController.new);

class CreateTicketController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> submit({
    required String subject,
    required String department,
    required String body,
    required TicketPriority priority,
    String stationId = '',
    String stationName = '',
    String ownerId = '',
    String orderId = '',
  }) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(ticketRepositoryProvider);
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (repo == null || uid == null) throw Exception('غير متاح.');
      final profile = ref.read(currentProfileProvider).value;
      final number = 'TK-${DateTime.now().millisecondsSinceEpoch % 100000}';
      await repo.create(Ticket(
        id: '',
        number: number,
        customerId: uid,
        customerName: profile?.fullName ?? 'عميل',
        customerPhone: profile?.phone ?? '',
        stationId: stationId,
        stationName: stationName,
        ownerId: ownerId,
        department: department,
        subject: subject,
        body: body,
        priority: priority,
        status: TicketStatus.open,
        orderId: orderId,
      ));
    });
    state = result;
    return !result.hasError;
  }
}

/// إجراءات التذكرة: إضافة رد، تغيير الحالة.
final ticketActionsProvider =
    AsyncNotifierProvider<TicketActionsController, void>(
        TicketActionsController.new);

class TicketActionsController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> reply(String ticketId, String body,
      {TicketStatus? newStatus}) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(ticketRepositoryProvider);
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (repo == null || uid == null) throw Exception('غير متاح.');
      final profile = ref.read(currentProfileProvider).value;
      await repo.addMessage(
        ticketId,
        TicketMessage(
          senderId: uid,
          senderName: profile?.fullName ?? 'مستخدم',
          body: body,
        ),
        newStatus: newStatus,
      );
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> setStatus(String ticketId, TicketStatus status) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(ticketRepositoryProvider);
      if (repo == null) throw Exception('غير متاح.');
      await repo.setStatus(ticketId, status);
    });
    state = result;
    return !result.hasError;
  }
}
