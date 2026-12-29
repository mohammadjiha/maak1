import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/app_snack.dart';
import '../../alerts/application/alerts_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../auth/presentation/widgets/confirm_email_card.dart';
import '../../home/presentation/owner_shell.dart';
import '../../splash/presentation/splash_screen.dart';
import '../application/station_owner_providers.dart';
import '../application/station_providers.dart';
import '../domain/station.dart';
import 'station_info_form_screen.dart';

/// بوابة صاحب المحطة: لا يدخل لوحته إلا بعد اعتماد الإدارة لمحطته.
/// أنشأ محطته ← أرسل الطلب ← «قيد المراجعة» ← عند الموافقة يصله إشعار ويدخل.
class OwnerGate extends ConsumerWidget {
  const OwnerGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // عند تحوّل حالة التوثيق من (غير موثّق) إلى (موثّق) نُطلق إشعار الموافقة.
    ref.listen<AsyncValue<Station?>>(myStationProvider, (prev, next) {
      final was = prev?.value?.isVerified ?? false;
      final now = next.value?.isVerified ?? false;
      if (!was && now) {
        ref.read(notificationsServiceProvider).show(
              id: 9001,
              title: 'تمت الموافقة على محطتك ✅',
              body: 'يمكنك الآن إدارة محطتك واستقبال الطلبات.',
            );
      }
    });

    return ref.watch(myStationProvider).when(
          loading: () => const SplashScreen(),
          // تعذّر معرفة حالة التوثيق: لا نفتح اللوحة لمحطة قد لا تكون معتمدة.
          error: (error, _) => _StationLoadError(error: error),
          data: (station) {
            if (station == null) return const _SubmitScreen();
            // محطة حظرها المشرف قبل اعتمادها: ليست «قيد المراجعة».
            if (station.blocked && !station.isVerified) {
              return const _BlockedStationScreen();
            }
            if (!station.isVerified) return _PendingScreen(station: station);
            // معتمدة ثم حُظرت: تبقى اللوحة ليُنهي طلباته الجارية، مع تنبيه
            // واضح؛ القواعد تمنعه من إعادة فتحها أو تعديلها.
            if (station.blocked) {
              return const Column(
                children: [
                  _BlockedStationBanner(),
                  Expanded(child: OwnerShell()),
                ],
              );
            }
            return const OwnerShell();
          },
        );
  }
}

/// تعذّر تحميل المحطة (انقطاع شبكة غالباً): إعادة محاولة أو خروج.
class _StationLoadError extends ConsumerWidget {
  const _StationLoadError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: AppErrorView(
                error: error,
                title: 'تعذّر تحميل بيانات محطتك',
                onRetry: () => ref.invalidate(myStationProvider),
              ),
            ),
            TextButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              child: const Text('تسجيل الخروج'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

/// المالك لم ينشئ محطته بعد — يرسل طلب التوثيق بإنشائها.
class _SubmitScreen extends ConsumerWidget {
  const _SubmitScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(createStationProvider).isLoading;
    return AuthScaffold(
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.storefront_rounded),
      title: 'سجّل محطتك',
      subtitle: 'أنشئ محطتك وأرسل طلب التوثيق. يراجعه فريق غيث، وعند '
          'الموافقة يصلك إشعار وتُفتح لك لوحة المحطة.',
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoadingButton(
            label: 'إنشاء محطتي وإرسال الطلب',
            icon: Icons.send_rounded,
            loading: busy,
            onPressed: () async {
              final ok = await ref.read(createStationProvider.notifier).create();
              if (context.mounted && !ok) {
                showAppSnack(context, 'تعذّر إرسال الطلب، حاول ثانية.',
                    type: SnackType.error);
              }
            },
          ),
          TextButton(
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
      children: const [
        _StepsCard(submitted: false, complete: false),
      ],
    );
  }
}

/// طلب المحطة قيد المراجعة — بانتظار موافقة الإدارة.
class _PendingScreen extends ConsumerWidget {
  const _PendingScreen({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final complete = station.isInfoComplete;
    return AuthScaffold(
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.hourglass_top_rounded),
      title: 'طلبك قيد المراجعة',
      subtitleWidget: Column(
        children: [
          StatusBadge(
            label: 'محطة ${station.name}',
            icon: Icons.storefront_rounded,
          ),
          const SizedBox(height: 10),
          Text(
            station.ownerEmailVerified
                ? 'يراجع فريق غيث بياناتك الآن. عند الموافقة يصلك إشعار '
                    'وتُفتح لك لوحة المحطة تلقائياً.'
                : 'أكّد بريدك أولاً، ثم يوثّق فريق غيث محطتك وتُفتح لك '
                    'لوحتها تلقائياً.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: AppColors.textSecondary, fontSize: 15, height: 1.6),
          ),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // الإجراء الأهم أثناء الانتظار: إكمال البيانات لتسريع الاعتماد.
          complete
              ? OutlinedButton.icon(
                  onPressed: () => _openForm(context),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  label: const Text('تعديل بيانات المحطة'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                )
              : ElevatedButton.icon(
                  onPressed: () => _openForm(context),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('استكمال بيانات المحطة'),
                ),
          TextButton(
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
      children: [
        // ملاحظة الإدارة على الطلب (طلب مستندات أو رفض) تظهر أولاً.
        if (station.reviewStatus == 'need_docs' ||
            station.reviewStatus == 'rejected') ...[
          _ReviewNote(station: station),
          const SizedBox(height: 14),
        ],
        if (!station.ownerEmailVerified) ...[
          ConfirmEmailCard(
            note: 'لا تتوثّق محطتك قبل تأكيده.',
            onConfirmed: () => ref
                .read(stationRepositoryProvider)
                .confirmOwnerEmail(station.id),
          ),
          const SizedBox(height: 14),
        ],
        _StepsCard(
          submitted: true,
          complete: complete,
          emailConfirmed: station.ownerEmailVerified,
        ),
        if (!complete) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.warningSoft,
              borderRadius: AppRadius.control,
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    color: AppColors.warning, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'أكمل بيانات محطتك (الموقع، الجوال، ساعات العمل) '
                    'لتسريع اعتمادها.',
                    style: TextStyle(
                        fontSize: 13, height: 1.5, color: AppColors.warningInk),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _openForm(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StationInfoFormScreen(station: station),
        ),
      );
}

/// رسالة الإدارة لصاحب المحطة بعد المراجعة.
class _ReviewNote extends StatelessWidget {
  const _ReviewNote({required this.station});
  final Station station;

  @override
  Widget build(BuildContext context) {
    final rejected = station.reviewStatus == 'rejected';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: rejected ? AppColors.dangerSoft : AppColors.warningSoft,
        borderRadius: AppRadius.control,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            rejected ? Icons.cancel_outlined : Icons.description_outlined,
            color: rejected ? AppColors.danger : AppColors.warning,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rejected
                      ? 'رُفض طلب التوثيق'
                      : 'الإدارة تطلب مستندات أو تعديلات',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: rejected ? AppColors.dangerInk : AppColors.warningInk,
                  ),
                ),
                if (station.reviewNote.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    station.reviewNote,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color:
                          rejected ? AppColors.dangerInk : AppColors.warningInk,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// مراحل الاعتماد بخط زمني عمودي.
class _StepsCard extends StatelessWidget {
  const _StepsCard({
    required this.submitted,
    required this.complete,
    this.emailConfirmed = false,
  });
  final bool submitted;
  final bool complete;
  final bool emailConfirmed;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        children: [
          _step(submitted, submitted ? false : true, 'تقديم الطلب',
              submitted ? 'تم إنشاء محطتك بنجاح' : 'أنشئ محطتك بزر واحد'),
          _step(emailConfirmed, submitted && !emailConfirmed, 'تأكيد البريد',
              emailConfirmed ? 'بريدك مؤكّد' : 'من الرابط الذي يصلك على بريدك'),
          _step(complete, submitted && !complete, 'استكمال البيانات',
              complete ? 'البيانات مكتملة' : 'الموقع، الجوال، ساعات العمل'),
          _step(false, submitted && complete && emailConfirmed,
              'مراجعة فريق غيث',
              submitted ? 'قيد المراجعة حالياً' : 'بعد تقديم الطلب',
              last: true),
        ],
      ),
    );
  }

  Widget _step(bool done, bool current, String title, String sub,
      {bool last = false}) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? AppColors.successInk
                      : current
                          ? AppColors.primary
                          : AppColors.water50,
                ),
                child: Icon(
                  done
                      ? Icons.check_rounded
                      : current
                          ? Icons.more_horiz_rounded
                          : Icons.circle,
                  size: done || current ? 16 : 8,
                  color: done || current ? Colors.white : AppColors.water200,
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: done ? AppColors.successInk : AppColors.water100,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14, top: 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: done || current
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      )),
                  Text(sub,
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12.5)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// تنبيه أعلى لوحة محطة محظورة.
class _BlockedStationBanner extends StatelessWidget {
  const _BlockedStationBanner();

  @override
  Widget build(BuildContext context) {
    return const Material(
      color: AppColors.dangerSoft,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            'أوقفت إدارة غيث محطتك، فلا تستقبل طلبات جديدة. يمكنك إنهاء '
            'طلباتك الجارية والتواصل مع الدعم.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13, height: 1.5, color: AppColors.dangerInk),
          ),
        ),
      ),
    );
  }
}

/// محطة أغلقتها إدارة غيث: لا تُفتح لوحتها حتى يرفع المشرف الإغلاق.
class _BlockedStationScreen extends ConsumerWidget {
  const _BlockedStationScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AuthScaffold(
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.block_rounded),
      title: 'محطتك مغلقة',
      subtitle: 'أغلقت إدارة غيث هذه المحطة، فلا تستقبل طلبات ولا يمكن '
          'تعديلها حالياً. إذا بتعتقد إنه في خطأ، تواصل مع الدعم.',
      bottom: TextButton(
        onPressed: () => ref.read(authRepositoryProvider).signOut(),
        child: const Text('تسجيل الخروج'),
      ),
      children: const [],
    );
  }
}
