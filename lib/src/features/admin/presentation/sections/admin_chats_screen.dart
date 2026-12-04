import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_errors.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_stations_screen.dart';
import 'admin_users_screen.dart';

/// اسم المحطة من قائمة المحطات (أو جزء من معرّفها إن لم تُعرف).
String adminStationName(List<Station> stations, String id) {
  final s = stations.where((x) => x.id == id).firstOrNull;
  if (s != null && s.name.isNotEmpty) return s.name;
  return id.length > 6 ? id.substring(0, 6) : id;
}

/// كل المحادثات العامة بين العملاء والمحطات (غير المرتبطة بطلب): المشرف
/// يطّلع عليها كلها ويفتح أي محادثة.
class AdminChatsScreen extends ConsumerStatefulWidget {
  const AdminChatsScreen({super.key});

  @override
  ConsumerState<AdminChatsScreen> createState() => _AdminChatsScreenState();
}

class _AdminChatsScreenState extends ConsumerState<AdminChatsScreen> {
  String _q = '';
  bool _awaitingOnly = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminStationChatsProvider);
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final all = async.value ?? const <AdminDoc>[];
    final q = _q.trim();
    final list = all.where((c) {
      if (_awaitingOnly && c.str('lastRole') != 'customer') return false;
      if (q.isEmpty) return true;
      return c.str('customerName').contains(q) ||
          adminStationName(stations, c.parentId ?? '').contains(q) ||
          c.str('lastText').contains(q);
    }).toList();

    return AdminPage(
      title: 'المحادثات',
      subtitle: '${all.length} محادثة بين عملاء ومحطات',
      body: adminPagedBody<AdminDoc>(
        async: async,
        items: list,
        idOf: (c) => '${c.parentId}/${c.id}',
        resetKey: (_q, _awaitingOnly),
        onRetry: () => ref.invalidate(adminStationChatsProvider),
        onRefresh: () async => ref.invalidate(adminStationChatsProvider),
        header: [
          AdminSearchField(
            hint: 'اسم العميل، المحطة، أو نص الرسالة',
            value: _q,
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 10),
          AdminFilterChips<bool>(
            options: const [
              (false, 'كل المحادثات'),
              (true, 'بانتظار رد المحطة'),
            ],
            selected: _awaitingOnly,
            onSelected: (v) => setState(() => _awaitingOnly = v),
          ),
          const SizedBox(height: 10),
        ],
        empty: const AdminEmptyLine('لا محادثات بعد',
            icon: Icons.forum_outlined),
        itemBuilder: (context, c) =>
            AdminStationChatTile(chat: c, stations: stations),
        action: adminDeleteAction<AdminDoc>(
          ref.read(adminRepositoryProvider)!,
          one: 'المحادثة',
          many: 'محادثات',
          run: (items) => deleteStationChats(ref, items),
          warning: 'تنحذف المحادثة كاملة برسائلها عند العميل والمحطة.',
        ),
      ),
    );
  }
}

/// حذف محادثات عامة مع كل رسائلها.
Future<void> deleteStationChats(WidgetRef ref, List<AdminDoc> chats) async {
  final repo = ref.read(adminRepositoryProvider)!;
  final paths = <String>[];
  for (final c in chats) {
    final base = 'stations/${c.parentId}/customerChats/${c.id}';
    final msgs = await repo.fetchSub('$base/messages', limit: 2000);
    paths
      ..addAll(msgs.map((m) => '$base/messages/${m.id}'))
      ..add(base);
  }
  await repo.deleteMany(paths);
}

/// سطر محادثة عامة: العميل ↔ المحطة وآخر رسالة.
class AdminStationChatTile extends StatelessWidget {
  const AdminStationChatTile(
      {super.key, required this.chat, required this.stations});
  final AdminDoc chat;
  final List<Station> stations;

  @override
  Widget build(BuildContext context) {
    final stationId = chat.parentId ?? '';
    final station = adminStationName(stations, stationId);
    final customer =
        chat.str('customerName').isEmpty ? 'عميل' : chat.str('customerName');
    final awaiting = chat.str('lastRole') == 'customer';
    return AdminListTile(
      leading: InitialAvatar(customer),
      title: '$customer ↔ $station',
      subtitle:
          '${awaiting ? 'العميل' : 'المحطة'}: ${chat.str('lastText')} · ${adminAgo(chat.date('lastAt'))}',
      trailing: awaiting
          ? const StatusBadge(label: 'بانتظار المحطة', tone: BadgeTone.warning)
          : null,
      onTap: () => pushAdmin(
        context,
        AdminConversationScreen(
          path: 'stations/$stationId/customerChats/${chat.id}/messages',
          title: '$customer ↔ $station',
          customerId: chat.id,
          stationId: stationId,
        ),
      ),
    );
  }
}

/// عرض محادثة كاملة (طلب أو محادثة عامة) للمشرف: كل الرسائل بأوقاتها
/// ومن أرسلها، مع حذف أي رسالة مسيئة بضغطة مطوّلة.
class AdminConversationScreen extends ConsumerWidget {
  const AdminConversationScreen({
    super.key,
    required this.path,
    required this.title,
    this.customerId = '',
    this.stationId = '',
  });

  /// مسار مجموعة الرسائل.
  final String path;
  final String title;
  final String customerId;
  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminMessagesProvider(path));
    final messages = async.value ?? const <AdminDoc>[];
    final repo = ref.read(adminRepositoryProvider)!;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(title, overflow: TextOverflow.ellipsis),
            Text(
              '${messages.length} رسالة · عرض الإدارة',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          if (customerId.isNotEmpty)
            IconButton(
              tooltip: 'ملف العميل',
              icon: const Icon(Icons.person_search_rounded),
              onPressed: () =>
                  pushAdmin(context, AdminUserDetailScreen(uid: customerId)),
            ),
          if (stationId.isNotEmpty)
            IconButton(
              tooltip: 'صفحة المحطة',
              icon: const Icon(Icons.storefront_rounded),
              onPressed: () => pushAdmin(
                  context, AdminStationDetailScreen(stationId: stationId)),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: async.isLoading && !async.hasValue
              ? const Center(child: CircularProgressIndicator())
              : async.hasError && !async.hasValue
                  ? AppErrorView(
                      error: async.error,
                      onRetry: () =>
                          ref.invalidate(adminMessagesProvider(path)))
                  : messages.isEmpty
                      ? const AdminEmptyLine('لا رسائل في هذه المحادثة',
                          icon: Icons.chat_bubble_outline_rounded)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: Text(
                                'اضغط مطوّلاً على أي رسالة لحذفها.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary),
                              ),
                            ),
                            for (final m in messages)
                              _Bubble(
                                m: m,
                                onDelete: () => runAdminAction(
                                  context,
                                  () => repo.delete('$path/${m.id}'),
                                  success: 'انحذفت الرسالة',
                                  confirmTitle: 'حذف هذه الرسالة؟',
                                  confirmMessage: m.str('text', const ['body']),
                                  confirmLabel: 'حذف',
                                  destructive: true,
                                  confirmIcon: Icons.delete_outline_rounded,
                                ),
                              ),
                          ],
                        ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.onDelete});
  final AdminDoc m;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final fromOwner = m.str('role') == 'owner';
    return Align(
      alignment: fromOwner
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: onDelete,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            color: fromOwner ? AppColors.primary.withValues(alpha: 0.10) : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fromOwner ? 'المحطة' : 'العميل',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: fromOwner ? AppColors.primary : AppColors.navy),
              ),
              const SizedBox(height: 2),
              Text(m.str('text', const ['body']),
                  style: const TextStyle(fontSize: 14, height: 1.5)),
              const SizedBox(height: 2),
              Text(
                adminDateTime(m.date('createdAt')),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
