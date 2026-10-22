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
    StreamProvider.autoDispose.family<List<TicketMessage>, String>((ref, id) {
  final repo = ref.watch(ticketRepositoryProvider);
  if (repo == null) return Stream.value(const []);
  return repo.watchMessages(id);
});

/// المحادثة المباشرة مع الإدارة: أحدث تذكرة عامة (غير مرتبطة بمحطة) فتحها
/// المستخدم. تبقى محادثة واحدة مستمرة؛ ردّه بعد حلّها يعيد فتحها.
final supportChatTicketProvider = Provider<Ticket?>((ref) {
  final mine = ref.watch(myTicketsProvider).value ?? const <Ticket>[];
  for (final t in mine) {
    if (t.stationId.isEmpty) return t; // القائمة مرتّبة الأحدث أولاً.
  }
  return null;
});

/// عدد تذاكر المستخدم التي فيها رد جديد لم يقرأه (من الدعم أو المحطة)،
/// زائد شكاوى جديدة على محطته إن كان صاحب محطة.
final unreadSupportCountProvider = Provider<int>((ref) {
  final mine = ref.watch(myTicketsProvider).value ?? const <Ticket>[];
  final owner = ref.watch(ownerTicketsProvider).value ?? const <Ticket>[];
  final uid = ref.watch(authStateProvider).value;
  return mine.where((t) => t.customerUnread).length +
      owner
          .where((t) =>
              t.customerId != uid &&
              t.lastSenderRole == TicketRole.customer &&
              t.status == TicketStatus.open)
          .length;
});

/// إنشاء تذكرة جديدة (من العميل).
final createTicketProvider =
    AsyncNotifierProvider<CreateTicketController, void>(
        CreateTicketController.new);

class CreateTicketController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// يبدأ المحادثة المباشرة مع الإدارة بأول رسالة، ويعيد معرّف التذكرة.
  Future<String?> startSupportChat(String body) async {
    state = const AsyncValue.loading();
    String? id;
    final result = await AsyncValue.guard(() async {
      id = await _create(
        subject: kSupportChatSubject,
        department: kTicketDepartments.last,
        body: body,
        priority: TicketPriority.medium,
      );
    });
    state = result;
    return result.hasError ? null : id;
  }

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
    final result = await AsyncValue.guard(() => _create(
          subject: subject,
          department: department,
          body: body,
          priority: priority,
          stationId: stationId,
          stationName: stationName,
          ownerId: ownerId,
          orderId: orderId,
        ));
    state = result;
    return !result.hasError;
  }

  Future<String> _create({
    required String subject,
    required String department,
    required String body,
    required TicketPriority priority,
    String stationId = '',
    String stationName = '',
    String ownerId = '',
    String orderId = '',
  }) async {
    final repo = ref.read(ticketRepositoryProvider);
    final uid = ref.read(authRepositoryProvider).currentUserId;
    if (repo == null || uid == null) throw Exception('غير متاح.');
    final profile = ref.read(currentProfileProvider).value;
    final number = 'TK-${DateTime.now().millisecondsSinceEpoch % 100000}';
    return repo.create(Ticket(
        requesterType: profile?.accountType.id ?? 'customer',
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
  }
}

/// إجراءات التذكرة: إضافة رد، تغيير الحالة.
final ticketActionsProvider =
    AsyncNotifierProvider<TicketActionsController, void>(
        TicketActionsController.new);

class TicketActionsController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// رد من صاحب التذكرة أو صاحب المحطة المعنيّة ([role]).
  Future<bool> reply(String ticketId, String body,
      {required TicketRole role, TicketStatus? newStatus}) async {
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
          role: role,
        ),
        newStatus: newStatus,
      );
    });
    state = result;
    return !result.hasError;
  }

  /// صاحب التذكرة فتح المحادثة (تختفي علامة «رد جديد»).
  Future<void> markRead(String ticketId) async {
    try {
      await ref.read(ticketRepositoryProvider)?.markReadByCustomer(ticketId);
    } catch (_) {}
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
