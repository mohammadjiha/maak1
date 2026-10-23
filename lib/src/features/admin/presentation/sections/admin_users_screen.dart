import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../addresses/domain/address.dart';
import '../../../orders/domain/order.dart';
import '../../../profile/domain/jordan_place_match.dart';
import '../../../profile/presentation/widgets/jordan_place_fields.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_account_panels.dart';
import 'admin_dashboard_screen.dart';
import 'admin_stations_screen.dart';

enum _UserStatus { all, active, disabled, blocked }

String userState(AdminDoc u) =>
    u.flag('blocked') ? 'blocked' : (u.flag('disabled') ? 'disabled' : 'active');

StatusBadge userStateBadge(AdminDoc u) => switch (userState(u)) {
      'blocked' => const StatusBadge(label: 'محظور', tone: BadgeTone.danger),
      'disabled' => const StatusBadge(label: 'معطّل', tone: BadgeTone.neutral),
      _ => const StatusBadge(label: 'نشط', tone: BadgeTone.success),
    };

bool isOwnerDoc(AdminDoc u) => u.str('accountType') == 'station_owner';

/// كل مستخدمي التطبيق (عملاء وأصحاب محطات) مع بحث وتصفية.
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  int _tab = 0; // 0 عملاء، 1 أصحاب محطات
  String _q = '';
  _UserStatus _status = _UserStatus.all;
  String _city = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminCollectionProvider('users'));
    final all = async.value ?? const <AdminDoc>[];
    final ofTab = all.where((u) => isOwnerDoc(u) == (_tab == 1)).toList();
    final cities = {
      for (final u in ofTab)
        if (u.str('city').isNotEmpty) u.str('city'),
    }.toList()
      ..sort();

    final list = newestFirst(ofTab.where((u) {
      if (_status != _UserStatus.all && userState(u) != _status.name) {
        return false;
      }
      if (_city.isNotEmpty && u.str('city') != _city) return false;
      final q = _q.trim();
      return q.isEmpty ||
          u.str('fullName').contains(q) ||
          u.str('phone').contains(q) ||
          u.str('email').contains(q);
    }));
    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'المستخدمون',
      subtitle: '${all.length} حساب مسجّل',
      body: adminPagedBody<AdminDoc>(
        async: async,
        items: list,
        idOf: (u) => u.id,
        resetKey: (_tab, _q, _status, _city),
        onRetry: () => ref.invalidate(adminCollectionProvider('users')),
        onRefresh: () async => ref.invalidate(adminCollectionProvider('users')),
        header: [
          SegmentedTabs(
            labels: [
              'العملاء (${all.where((u) => !isOwnerDoc(u)).length})',
              'أصحاب المحطات (${all.where(isOwnerDoc).length})',
            ],
            index: _tab,
            onChanged: (i) => setState(() {
              _tab = i;
              _city = '';
            }),
          ),
          const SizedBox(height: 10),
          AdminSearchField(
            hint: 'الاسم، الجوال، أو البريد',
            value: _q,
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 10),
          AdminFilterChips<_UserStatus>(
            options: const [
              (_UserStatus.all, 'كل الحالات'),
              (_UserStatus.active, 'نشط'),
              (_UserStatus.disabled, 'معطّل'),
              (_UserStatus.blocked, 'محظور'),
            ],
            selected: _status,
            onSelected: (s) => setState(() => _status = s),
          ),
          if (cities.length > 1) ...[
            const SizedBox(height: 8),
            AdminFilterChips<String>(
              options: [
                ('', 'كل المدن'),
                for (final c in cities) (c, c),
              ],
              selected: _city,
              onSelected: (c) => setState(() => _city = c),
            ),
          ],
          const SizedBox(height: 10),
        ],
        empty: const AdminEmptyLine('لا يوجد مستخدمون مطابقون',
            icon: Icons.groups_outlined),
        itemBuilder: (context, u) => AdminListTile(
          leading: InitialAvatar(u.str('fullName'),
              icon: isOwnerDoc(u) ? Icons.storefront_rounded : null),
          title: u.str('fullName').isEmpty ? 'بلا اسم' : u.str('fullName'),
          subtitle: [
            if (u.str('phone').isNotEmpty) '\u2066${u.str('phone')}\u2069',
            [u.str('city'), u.str('region')]
                .where((e) => e.isNotEmpty)
                .join('، '),
          ].where((e) => e.isNotEmpty).join(' · '),
          trailing: userStateBadge(u),
          onTap: () => pushAdmin(context, AdminUserDetailScreen(uid: u.id)),
        ),
        action: adminDeleteAction<AdminDoc>(
          repo,
          one: 'المستخدم',
          many: 'مستخدمين',
          pathOf: (u) => 'users/${u.id}',
          warning: kUserDeleteNote,
        ),
      ),
    );
  }
}

/// توضيح حذف المستخدم: الملف يُحذف، أما حساب الدخول فمن Firebase Console.
const kUserDeleteNote =
    'ينحذف ملفه من قاعدة البيانات. حساب الدخول نفسه بيضل بـ Firebase '
    'Authentication؛ لو رجع دخل رح يطلب منه يكمل بياناته من جديد. '
    'لإيقافه بدون حذف استخدم «حظر».';

/// تفاصيل مستخدم: الملف، الإحصاءات، العناوين، الطلبات، وإجراءات الإدارة.
class AdminUserDetailScreen extends ConsumerWidget {
  const AdminUserDetailScreen({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminDocProvider('users/$uid'));
    final u = async.value;
    if (u == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('المستخدم')),
        body: async.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const AdminEmptyLine(
                'لا يوجد ملف لهذا المستخدم (ربما لم يُكمل التسجيل أو حذف حسابه)'),
      );
    }

    final owner = isOwnerDoc(u);
    final orders =
        ref.watch(adminCustomerOrdersProvider(uid)).value ?? const <Order>[];
    final spend = orders
        .where((o) => o.status == OrderStatus.delivered)
        .fold<double>(0, (s, o) => s + o.total);
    final addresses = ref.watch(adminCollectionProvider('users/$uid/addresses'));
    final repo = ref.read(adminRepositoryProvider)!;
    final email = u.str('email');
    final stationId = u.str('stationId').isNotEmpty ? u.str('stationId') : uid;

    return AdminPage(
      title: u.str('fullName').isEmpty ? 'مستخدم' : u.str('fullName'),
      subtitle: owner ? 'صاحب محطة' : 'عميل',
      actions: [
        IconButton(
          tooltip: 'تعديل البيانات',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _edit(context, ref, u),
        ),
        IconButton(
          tooltip: 'حذف المستخدم نهائياً',
          icon: const Icon(Icons.delete_outline_rounded,
              color: AppColors.danger),
          onPressed: () async {
            final nav = Navigator.of(context);
            final ok = await runAdminAction(
              context,
              () => repo.delete('users/$uid'),
              success: 'انحذف المستخدم نهائياً',
              confirmTitle: 'حذف المستخدم نهائياً؟',
              confirmMessage: 'وما في تراجع. $kUserDeleteNote',
              confirmLabel: 'حذف نهائي',
              destructive: true,
              confirmIcon: Icons.delete_outline_rounded,
            );
            if (ok) nav.maybePop();
          },
        ),
      ],
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              InitialAvatar(u.str('fullName'), size: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.str('fullName'),
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                    Text(
                      [u.str('city'), u.str('district'), u.str('region')]
                          .where((e) => e.isNotEmpty)
                          .join('، '),
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, children: [
                      userStateBadge(u),
                      StatusBadge(
                        label: owner ? 'صاحب محطة' : 'عميل',
                        icon: owner
                            ? Icons.storefront_rounded
                            : Icons.person_rounded,
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminKpiGrid(children: [
          AdminKpi(
              icon: Icons.receipt_long_rounded,
              value: '${orders.length}',
              label: 'عدد الطلبات'),
          AdminKpi(
              icon: Icons.payments_rounded,
              value: adminMoney(spend),
              label: 'إجمالي المشتريات',
              color: AppColors.success),
        ]),
        const SizedBox(height: 12),
        AdminPanel(
          title: 'الملف الشخصي',
          icon: Icons.badge_outlined,
          child: Column(children: [
            AdminInfoRow('رقم الجوال', u.str('phone'),
                ltr: true,
                onTap: u.str('phone').isEmpty
                    ? null
                    : () => adminCall(u.str('phone'))),
            AdminInfoRow('البريد', email, ltr: true),
            AdminInfoRow('تاريخ الانضمام',
                adminDate(u.date('createdAt', const ['joinedAt', 'updatedAt']))),
            AdminInfoRow('آخر طلب',
                orders.isEmpty ? '' : adminAgo(orders.first.createdAt)),
            AdminInfoRow('المعرّف', uid, ltr: true),
          ]),
        ),
        if (owner)
          AdminListTile(
            leading: const IconSquare(Icons.water_drop_rounded),
            title: 'محطة هذا المستخدم',
            subtitle: 'فتح تفاصيل المحطة وإدارتها',
            trailing: const Icon(Icons.chevron_left_rounded,
                color: AppColors.textTertiary),
            onTap: () =>
                pushAdmin(context, AdminStationDetailScreen(stationId: stationId)),
          ),
        AdminPanel(
          title: 'إجراءات الحساب',
          icon: Icons.admin_panel_settings_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تعطيل الحساب مؤقتاً'),
                subtitle: const Text('لا يستطيع الدخول حتى تعيد تفعيله'),
                value: u.flag('disabled'),
                onChanged: (v) => runAdminAction(
                  context,
                  () => _setFlag(repo, owner, stationId, 'disabled', v),
                  success: v
                      ? (owner ? 'عُطّل الحساب وأُوقفت محطته' : 'عُطّل الحساب')
                      : (owner
                          ? 'فُعّل الحساب. المحطة تبقى موقوفة حتى ترفع حظرها من صفحتها'
                          : 'فُعّل الحساب'),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('حظر المستخدم'),
                subtitle: const Text('منع دائم من استخدام التطبيق'),
                value: u.flag('blocked'),
                activeTrackColor: AppColors.danger,
                onChanged: (v) => runAdminAction(
                  context,
                  () => _setFlag(repo, owner, stationId, 'blocked', v),
                  success: v
                      ? (owner ? 'حُظر المستخدم وأُوقفت محطته' : 'حُظر المستخدم')
                      : (owner
                          ? 'رُفع الحظر. المحطة تبقى موقوفة حتى ترفع حظرها من صفحتها'
                          : 'رُفع الحظر'),
                  confirmTitle: v ? 'حظر هذا المستخدم؟' : null,
                  confirmMessage: u.str('fullName'),
                  destructive: true,
                  confirmIcon: Icons.block_rounded,
                ),
              ),
              if (u.str('phone').isNotEmpty)
                TextButton.icon(
                  onPressed: () => runAdminAction(
                    context,
                    () async {
                      final ok = await repo.releasePhone(u.str('phone'), uid);
                      if (!ok) throw Exception('الرقم مش مربوط بهذا الحساب');
                    },
                    success: 'انفكّ ارتباط الرقم، بيقدر يسجّل فيه من جديد',
                    confirmTitle: 'فكّ ارتباط رقم الجوال؟',
                    confirmMessage: 'الرقم ${u.str('phone')} بيصير متاح '
                        'للتسجيل بحساب جديد.',
                    confirmIcon: Icons.phonelink_erase_rounded,
                  ),
                  icon: const Icon(Icons.phonelink_erase_rounded, size: 18),
                  label: const Text('فكّ ارتباط رقم الجوال'),
                ),
              if (email.isNotEmpty)
                TextButton.icon(
                  onPressed: () => runAdminAction(
                    context,
                    () => repo.sendPasswordReset(email),
                    success: 'أُرسل رابط تعيين كلمة المرور',
                    confirmTitle: 'إرسال رابط كلمة المرور؟',
                    confirmMessage: email,
                    confirmIcon: Icons.key_rounded,
                  ),
                  icon: const Icon(Icons.key_rounded, size: 18),
                  label: const Text('إرسال رابط تعيين كلمة المرور'),
                ),
            ],
          ),
        ),
        AdminPanel(
          title: 'العناوين المحفوظة',
          icon: Icons.place_outlined,
          child: addresses.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(8),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => const Text('تعذّر تحميل العناوين'),
            data: (list) => list.isEmpty
                ? const Text('لا عناوين محفوظة',
                    style: TextStyle(color: AppColors.textSecondary))
                : Column(children: [
                    for (final a in list)
                      _AddressRow(
                        a: Address.fromMap(a.id, a.data),
                        onDelete: () => runAdminAction(
                          context,
                          () => repo.delete('users/$uid/addresses/${a.id}'),
                          success: 'انحذف العنوان',
                          confirmTitle: 'حذف هذا العنوان؟',
                          confirmMessage: a.str('label'),
                          destructive: true,
                          confirmIcon: Icons.delete_outline_rounded,
                        ),
                      ),
                  ]),
          ),
        ),
        AdminWalletPanel(uid: uid),
        AdminPaymentMethodsPanel(uid: uid),
        AdminUserActivityPanels(uid: uid),
        const SectionHeader(title: 'طلبات هذا المستخدم'),
        if (orders.isEmpty)
          const AdminEmptyLine('لا طلبات')
        else
          for (final o in orders.take(15)) AdminOrderTile(order: o),
      ],
    );
  }

  /// يضبط الحظر/التعطيل على الحساب. صاحب المحطة المحظور لا يدخل التطبيق،
  /// فلو بقيت محطته ظاهرة لاستقبلت طلبات لا يعالجها أحد: نوقفها معه. رفع
  /// الحظر لا يعيدها تلقائياً (قد تكون موقوفة لسبب آخر)، بل من صفحة المحطة.
  Future<void> _setFlag(AdminRepository repo, bool owner, String stationId,
      String flag, bool value) async {
    await repo.merge('users/$uid', {flag: value});
    if (owner && value) {
      // لا نُنشئ محطة لمالك لم يسجّل محطته بعد.
      await repo.updateIfExists(
          'stations/$stationId', {'blocked': true, 'isOpen': false});
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, AdminDoc u) async {
    final name = TextEditingController(text: u.str('fullName'));
    final phone = TextEditingController(text: u.str('phone'));
    // المكان من نفس القوائم التي يختار منها المستخدم عند التسجيل.
    var accountType = isOwnerDoc(u) ? 'station_owner' : 'customer';
    var place = resolveJordanPlace(
        u.str('city'), u.str('district'), u.str('region'));
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('تعديل بيانات المستخدم',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'الاسم الكامل')),
            const SizedBox(height: 10),
            TextField(
                controller: phone,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم الجوال')),
            const SizedBox(height: 10),
            StatefulBuilder(
              builder: (ctx, setSheet) => SegmentedTabs(
                labels: const ['عميل', 'صاحب محطة'],
                index: accountType == 'station_owner' ? 1 : 0,
                onChanged: (i) => setSheet(() =>
                    accountType = i == 1 ? 'station_owner' : 'customer'),
              ),
            ),
            const SizedBox(height: 10),
            StatefulBuilder(
              builder: (ctx, setSheet) => JordanPlaceFields(
                city: place.city,
                district: place.district,
                region: place.region,
                onChanged: (c, d, r) =>
                    setSheet(() => place = (city: c, district: d, region: r)),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (save == true && context.mounted) {
      await runAdminAction(
        context,
        () => ref.read(adminRepositoryProvider)!.merge('users/${u.id}', {
          'fullName': name.text.trim(),
          'phone': phone.text.trim(),
          'accountType': accountType,
          if (place.city != null) 'city': place.city,
          if (place.district != null) 'district': place.district,
          if (place.region != null) 'region': place.region,
        }),
        success: 'حُفظت بيانات المستخدم',
      );
    }
    // بعد انتهاء حركة إغلاق الورقة.
    Future.delayed(const Duration(milliseconds: 500), () {
      for (final c in [name, phone]) {
        c.dispose();
      }
    });
  }
}

/// عنوان محفوظ للعميل بكل تفاصيله كما يراها المندوب، مع فتح موقعه.
class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.a, required this.onDelete});
  final Address a;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final extra = [
      if (a.landmark.isNotEmpty) 'علامة: ${a.landmark}',
      if (a.phone.isNotEmpty) 'هاتف: ${a.phone}',
    ].join(' · ');
    return InkWell(
      onTap: a.hasCoordinates
          ? () => adminOpenUrl(mapLinkFor(a.latitude!, a.longitude!))
          : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              a.hasCoordinates ? Icons.place_rounded : Icons.wrong_location_outlined,
              size: 20,
              color: a.hasCoordinates ? AppColors.primary : AppColors.warning,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${a.label.isEmpty ? 'عنوان' : a.label}${a.isDefault ? ' (الافتراضي)' : ''}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  Text(a.summary,
                      style: const TextStyle(
                          fontSize: 12.5, height: 1.5, color: AppColors.textSecondary)),
                  if (extra.isNotEmpty)
                    Text(extra,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  Text(
                    a.hasCoordinates
                        ? 'فتح الموقع على الخريطة'
                        : 'بدون دبوس على الخريطة',
                    style: TextStyle(
                        fontSize: 12,
                        color: a.hasCoordinates
                            ? AppColors.primary
                            : AppColors.warning),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'حذف العنوان',
              icon: const Icon(Icons.delete_outline_rounded,
                  size: 20, color: AppColors.danger),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
