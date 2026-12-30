import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/prefs/hidden_items.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/paged_list.dart';
import '../account_type/domain/account_type.dart';
import '../auth/application/auth_providers.dart';
import '../profile/application/profile_providers.dart';
import '../../core/data/safe_read.dart';

class Announcement {
  Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String audience;
  final DateTime? createdAt;

  factory Announcement.fromDoc(String id, Map<String, dynamic> m) {
    final t = m['createdAt'];
    return Announcement(
      id: id,
      title: readAs<String>(m['title']) ?? '',
      body: readAs<String>(m['body']) ?? '',
      audience: readAs<String>(m['audience']) ?? 'all',
      createdAt: t is Timestamp ? t.toDate() : null,
    );
  }
}

/// إعلانات المنصّة الموجّهة لجمهور المستخدم الحالي (الجميع/العملاء/المحطات).
final announcementsProvider = StreamProvider<List<Announcement>>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(const []);
  final profile = ref.watch(currentProfileProvider).value;
  final aud = profile?.accountType == AccountType.stationOwner
      ? 'owners'
      : 'customers';
  return FirebaseFirestore.instance
      .collection('announcements')
      .snapshots()
      .map((s) {
    final list = s.docs
        .map((d) => Announcement.fromDoc(d.id, d.data()))
        .where((a) => a.audience == 'all' || a.audience == aud)
        .toList();
    list.sort((a, b) =>
        (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return list;
  });
});

/// شاشة الإعلانات التي يبثّها المشرف.
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(announcementsProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('الإعلانات'), centerTitle: true),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (all) {
          // يخفيها المستخدم محلياً (نفس مساحة إخفاء مركز التنبيهات).
          final hidden = ref.watch(hiddenItemsProvider('announcements'));
          final list = all.where((a) => !hidden.contains(a.id)).toList();
          final hiddenCtrl = ref.read(hiddenItemsControllerProvider.notifier);
          return PagedList<Announcement>(
            items: list,
            idOf: (a) => a.id,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            spacing: 10,
            empty: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.campaign_outlined, size: 64, color: Colors.grey),
                SizedBox(height: 12),
                Text('لا توجد إعلانات حالياً'),
              ],
            ),
            action: ListBulkAction<Announcement>(
              run: (items) =>
                  hiddenCtrl.hideAll('announcements', items.map((a) => a.id)),
              undo: (items) =>
                  hiddenCtrl.unhideAll('announcements', items.map((a) => a.id)),
              doneMessage: (n) => n == 1 ? 'انحذف الإعلان' : 'انحذفت $n إعلانات',
            ),
            itemBuilder: (_, a) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.campaign,
                                color: AppColors.primary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(a.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(a.body,
                            style: const TextStyle(height: 1.6)),
                        if (a.createdAt != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${a.createdAt!.year}/${a.createdAt!.month}/${a.createdAt!.day}',
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  );
                },
          );
        },
      ),
    );
  }
}
