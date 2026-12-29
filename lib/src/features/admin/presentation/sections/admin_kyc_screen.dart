import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_stations_screen.dart';

StatusBadge _reviewBadge(AdminDoc? d) => switch (d?.str('reviewStatus')) {
      'need_docs' =>
        const StatusBadge(label: 'بانتظار مستندات', tone: BadgeTone.water),
      'rejected' => const StatusBadge(label: 'مرفوض', tone: BadgeTone.danger),
      _ => const StatusBadge(label: 'قيد المراجعة', tone: BadgeTone.warning),
    };

/// طلبات توثيق المحطات الجديدة.
class AdminKycScreen extends ConsumerWidget {
  const AdminKycScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminStationsProvider);
    final stations = async.value ?? const <Station>[];
    final docs = ref.watch(adminStationDocsProvider).value ?? const {};
    final pending = stations.where((s) => !s.isVerified && !s.blocked).toList()
      ..sort((a, b) => (docs[b.id]?.sortTime ?? DateTime(0))
          .compareTo(docs[a.id]?.sortTime ?? DateTime(0)));
    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'طلبات التوثيق',
      subtitle: '${pending.length} طلب معلّق',
      body: adminPagedBody<Station>(
        async: async,
        items: pending,
        idOf: (s) => s.id,
        onRetry: () => ref.invalidate(adminStationsProvider),
        empty: const AdminEmptyLine('لا طلبات توثيق معلّقة 🎉',
            icon: Icons.verified_user_outlined),
        itemBuilder: (context, s) => AdminListTile(
          leading: WaterThumb(imageUrl: s.logoUrl, size: 44, radius: 12),
          title: s.name.isEmpty ? 'محطة بلا اسم' : s.name,
          subtitle:
              '${s.shortAddress} · قُدّم ${adminAgo(docs[s.id]?.date('createdAt'))}'
              '${s.isInfoComplete ? '' : ' · بيانات ناقصة'}'
              '${s.ownerEmailVerified ? '' : ' · البريد غير مؤكّد'}',
          trailing: _reviewBadge(docs[s.id]),
          onTap: () => pushAdmin(context, AdminKycReviewScreen(stationId: s.id)),
        ),
        // لحذف طلبات التسجيل الوهمية/المكرّرة. للرفض العادي استخدم المراجعة.
        action: adminDeleteAction<Station>(
          repo,
          one: 'طلب التوثيق',
          many: 'طلبات',
          run: (items) => repo.deleteStations(items.map((s) => s.id)),
          warning: 'تنحذف المحطة المقدَّمة كاملة. للرفض مع سبب افتح الطلب '
              'واختر «رفض».',
        ),
      ),
    );
  }
}

/// مراجعة طلب توثيق: كل بيانات المحطة والمالك والتراخيص، ثم القرار.
class AdminKycReviewScreen extends ConsumerStatefulWidget {
  const AdminKycReviewScreen({super.key, required this.stationId});
  final String stationId;

  @override
  ConsumerState<AdminKycReviewScreen> createState() =>
      _AdminKycReviewScreenState();
}

class _AdminKycReviewScreenState extends ConsumerState<AdminKycReviewScreen> {
  final _note = TextEditingController();
  bool _noteLoaded = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _decide(String status, {required bool emailVerified}) async {
    final repo = ref.read(adminRepositoryProvider)!;
    if (status == 'approved' && !emailVerified) {
      await runAdminAction(context, () async => throw Exception(ownerEmailPending));
      return;
    }
    final note = _note.text.trim();
    if (status == 'need_docs' && note.isEmpty) {
      await runAdminAction(context, () async {
        throw Exception('اكتب في الملاحظات المستندات المطلوبة أولاً.');
      });
      return;
    }
    final data = <String, dynamic>{
      'reviewStatus': status,
      'reviewNote': note,
      if (status != 'need_docs') 'reviewedAt': AdminRepository.serverTime,
      if (status == 'approved') 'isVerified': true,
      if (status == 'rejected') 'isVerified': false,
    };
    final ok = await runAdminAction(
      context,
      () => repo.merge('stations/${widget.stationId}', data),
      success: switch (status) {
        'approved' => 'تمت الموافقة — سيصل صاحب المحطة إشعار ويُفتح له الدخول',
        'rejected' => 'رُفض الطلب',
        _ => 'أُرسل طلب المستندات الإضافية',
      },
      confirmTitle: switch (status) {
        'approved' => 'قبول المحطة وتوثيقها؟',
        'rejected' => 'رفض طلب التوثيق؟',
        _ => null,
      },
      confirmMessage: note.isEmpty ? null : 'الملاحظة: $note',
      destructive: status == 'rejected',
      confirmIcon: status == 'approved'
          ? Icons.verified_rounded
          : Icons.cancel_outlined,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final station = ref
        .watch(adminStationsProvider)
        .value
        ?.where((s) => s.id == widget.stationId)
        .firstOrNull;
    final doc = ref.watch(adminStationDocsProvider).value?[widget.stationId];
    if (station == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('مراجعة الطلب')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!_noteLoaded && doc != null) {
      _note.text = doc.str('reviewNote');
      _noteLoaded = true;
    }
    final owner = station.ownerId.isEmpty
        ? null
        : ref.watch(adminDocProvider('users/${station.ownerId}')).value;
    final products = ref
        .watch(adminSubCollectionProvider('stations/${station.id}/products'));
    // المستندات في الوثيقة الخاصة؛ الطلبات القديمة قد تبقى على وثيقة المحطة.
    final kyc =
        ref.watch(adminDocProvider('stations/${station.id}/private/kyc')).value;
    String kycUrl(String key) {
      final v = kyc?.str(key) ?? '';
      return v.isNotEmpty ? v : (doc?.str(key) ?? '');
    }
    Future<void> decide(String status) => _decide(status,
        emailVerified: station.ownerEmailVerified || station.isVerified);
    final idUrl = kycUrl('idImageUrl');
    final licenseUrl = kycUrl('licensePdfUrl');

    Widget kv(String k, String v, {bool ltr = false, VoidCallback? onTap}) =>
        AdminInfoRow(k, v.isEmpty ? 'غير مُدخل' : v,
            ltr: ltr,
            onTap: v.isEmpty ? null : onTap,
            valueColor: v.isEmpty ? AppColors.dangerInk : null);

    return AdminPage(
      title: 'مراجعة طلب التوثيق',
      subtitle:
          '#KYC-${station.id.substring(0, station.id.length.clamp(0, 4)).toUpperCase()} · ${adminDate(doc?.date('createdAt'))}',
      actions: [
        IconButton(
          tooltip: 'تفاصيل المحطة الكاملة',
          icon: const Icon(Icons.open_in_new_rounded),
          onPressed: () => pushAdmin(
              context, AdminStationDetailScreen(stationId: station.id)),
        ),
      ],
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              WaterThumb(imageUrl: station.logoUrl, size: 56, radius: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(station.name,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    _reviewBadge(doc),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminPanel(
          title: 'المالك',
          icon: Icons.person_rounded,
          child: Column(children: [
            kv('الاسم', owner?.str('fullName', const ['name']) ?? ''),
            kv('الجوال', owner?.str('phone') ?? '',
                ltr: true, onTap: () => adminCall(owner?.str('phone') ?? '')),
            kv('البريد', owner?.str('email') ?? '', ltr: true),
            AdminInfoRow(
              'تأكيد البريد',
              station.ownerEmailVerified ? 'مؤكّد' : 'غير مؤكّد',
              valueColor: station.ownerEmailVerified
                  ? AppColors.successInk
                  : AppColors.dangerInk,
            ),
          ]),
        ),
        AdminPanel(
          title: 'الهوية والتراخيص',
          icon: Icons.badge_outlined,
          child: Column(children: [
            kv('السجل التجاري', doc?.str('commercialRegister') ?? ''),
            kv('انتهاء الترخيص', doc?.str('licenseExpiry') ?? ''),
            kv('صورة الهوية', idUrl.isEmpty ? '' : 'عرض',
                onTap: () => adminOpenUrl(idUrl)),
            kv('ترخيص البلدية', licenseUrl.isEmpty ? '' : 'فتح الملف',
                onTap: () => adminOpenUrl(licenseUrl)),
          ]),
        ),
        AdminPanel(
          title: 'الموقع والتواصل',
          icon: Icons.place_rounded,
          child: Column(children: [
            kv('المحافظة', station.city),
            kv('اللواء', station.district),
            kv('المنطقة', station.region),
            kv('العنوان التفصيلي', station.address),
            kv('جوال المحطة', station.phone, ltr: true),
            kv(
                'الإحداثيات',
                station.hasLocation
                    ? '${station.latitude.toStringAsFixed(5)}, ${station.longitude.toStringAsFixed(5)}'
                    : '',
                ltr: true,
                onTap: station.hasLocation
                    ? () => adminOpenUrl(
                        mapLinkFor(station.latitude, station.longitude))
                    : null),
            kv(
                'ساعات العمل',
                station.hasWorkingHours
                    ? '${station.opensAt} - ${station.closesAt}'
                    : '',
                ltr: true),
          ]),
        ),
        AdminPanel(
          title: 'الواجهة والمنتجات',
          icon: Icons.storefront_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (station.imageUrl.isNotEmpty || station.logoUrl.isNotEmpty)
                SizedBox(
                  height: 90,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final url in [station.imageUrl, station.logoUrl])
                        if (url.isNotEmpty)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ClipRRect(
                              borderRadius: AppRadius.control,
                              child: Image.network(url,
                                  width: 120,
                                  height: 90,
                                  cacheWidth: 360,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const WaterThumb(size: 90)),
                            ),
                          ),
                    ],
                  ),
                )
              else
                const Text('لا صور مرفوعة',
                    style: TextStyle(color: AppColors.dangerInk)),
              const SizedBox(height: 8),
              products.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => const SizedBox.shrink(),
                data: (list) => list.isEmpty
                    ? const Text('لم تُضف منتجات بعد',
                        style: TextStyle(color: AppColors.textSecondary))
                    : Column(children: [
                        for (final p in list)
                          AdminInfoRow(p.str('name'),
                              adminMoney(p.number('price'), digits: 2)),
                      ]),
              ),
            ],
          ),
        ),
        AdminPanel(
          title: 'المعلومات المالية',
          icon: Icons.account_balance_outlined,
          child: Column(children: [
            kv('اسم البنك', doc?.str('bankName') ?? ''),
            kv('الآيبان (IBAN)', doc?.str('iban') ?? '', ltr: true),
          ]),
        ),
        AdminPanel(
          title: 'القرار',
          icon: Icons.gavel_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText:
                      'ملاحظات المشرف (تظهر لصاحب المحطة عند الرفض أو طلب مستندات)',
                ),
              ),
              const SizedBox(height: 12),
              if (!station.ownerEmailVerified && !station.isVerified) ...[
                const Text(ownerEmailPending,
                    style: TextStyle(
                        fontSize: 13,
                        height: 1.6,
                        color: AppColors.dangerInk)),
                const SizedBox(height: 10),
              ],
              ElevatedButton.icon(
                onPressed: station.ownerEmailVerified || station.isVerified
                    ? () => decide('approved')
                    : null,
                icon: const Icon(Icons.verified_rounded),
                label: const Text('قبول المحطة وتوثيقها'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successInk),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => decide('need_docs'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: const Text('طلب مستندات'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => decide('rejected'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: AppColors.danger,
                    ),
                    child: const Text('رفض الطلب'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}
