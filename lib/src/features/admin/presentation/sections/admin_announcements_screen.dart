import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../widgets/admin_ui.dart';

const _audiences = [
  ('all', 'الجميع'),
  ('customers', 'العملاء'),
  ('owners', 'أصحاب المحطات'),
];

/// بثّ إعلانات تظهر داخل التطبيق في مركز التنبيهات.
class AdminAnnouncementsScreen extends ConsumerStatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  ConsumerState<AdminAnnouncementsScreen> createState() =>
      _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState
    extends ConsumerState<AdminAnnouncementsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  int _audience = 0;
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _title.text.trim(), b = _body.text.trim();
    if (t.isEmpty || b.isEmpty) {
      await runAdminAction(context, () async {
        throw Exception('أدخل العنوان والنص.');
      });
      return;
    }
    setState(() => _sending = true);
    final ok = await runAdminAction(
      context,
      () => ref.read(adminRepositoryProvider)!.add('announcements', {
        'title': t,
        'body': b,
        'audience': _audiences[_audience].$1,
        'createdAt': AdminRepository.serverTime,
      }),
      success: 'بُثّ الإعلان ✅',
      confirmTitle: 'بثّ الإعلان لـ«${_audiences[_audience].$2}»؟',
      confirmMessage: t,
      confirmIcon: Icons.campaign_rounded,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _title.clear();
      _body.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminCollectionProvider('announcements'));
    final list = newestFirst(async.value ?? const []);
    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'الإعلانات',
      body: adminPagedBody<AdminDoc>(
        async: async,
        items: list,
        idOf: (a) => a.id,
        onRetry: () => ref.invalidate(adminCollectionProvider('announcements')),
        header: [
          AdminPanel(
            title: 'بثّ إعلان جديد',
            icon: Icons.campaign_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'العنوان'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _body,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                      labelText: 'النص',
                      hintText: 'نص الإعلان الذي يظهر داخل التطبيق…'),
                ),
                const SizedBox(height: 10),
                const Text('الجمهور المستهدف',
                    style: TextStyle(
                        fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                SegmentedTabs(
                  labels: [for (final a in _audiences) a.$2],
                  index: _audience,
                  onChanged: (i) => setState(() => _audience = i),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('بثّ الإعلان'),
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'الإعلانات المنشورة'),
        ],
        empty: const AdminEmptyLine('لا إعلانات بعد',
            icon: Icons.campaign_outlined),
        itemBuilder: (_, a) => AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(a.str('title'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                StatusBadge(
                  label: _audiences
                          .where((x) => x.$1 == a.str('audience'))
                          .firstOrNull
                          ?.$2 ??
                      'الجميع',
                  tone: BadgeTone.water,
                ),
              ]),
              const SizedBox(height: 6),
              Text(a.str('body'), style: const TextStyle(height: 1.6)),
              const SizedBox(height: 6),
              Text(adminDateTime(a.date('createdAt')),
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
        ),
        action: adminDeleteAction<AdminDoc>(
          repo,
          one: 'الإعلان',
          many: 'إعلانات',
          pathOf: (a) => 'announcements/${a.id}',
          warning: 'يختفي من تطبيقات المستخدمين.',
        ),
      ),
    );
  }
}
