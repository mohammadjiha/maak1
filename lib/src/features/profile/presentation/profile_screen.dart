import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/storage/image_upload_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_snack.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../application/account_deletion_controller.dart';
import '../../alerts/application/alerts_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../legal/legal_screen.dart';
import '../../payments/presentation/payment_methods_screen.dart';
import '../../payments/presentation/payment_history_screen.dart';
import '../../support/presentation/support_screen.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../../subscriptions/presentation/owner_finance_screen.dart';
import '../../announcements/announcements.dart';
import '../../account_type/domain/account_type.dart';
import '../application/profile_providers.dart';
import '../domain/user_profile.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('حسابي', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('خطأ: $error')),
        data: (profile) {
          if (profile == null) return const Center(child: Text('لا يوجد بيانات'));
          return _buildBody(context, ref, profile);
        },
      ),
    );
  }


  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '👤';
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts[1].characters.first : '';
    return (first + second).toUpperCase();
  }

  /// يختار صورة (كاميرا/معرض) يرفعها ويحفظها في الملف الشخصي فتظهر للجميع.
  Future<void> _changeAvatar(
      BuildContext context, WidgetRef ref, UserProfile profile) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختيار من المعرض'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('التقاط صورة'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            if (profile.photoUrl.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('إزالة الصورة',
                    style: TextStyle(color: Colors.red)),
                onTap: () => Navigator.pop(context, null),
              ),
          ],
        ),
      ),
    );
    // ملاحظة: إغلاق الورقة يعيد null؛ لا نميّز هنا بين الإزالة والإلغاء إلا
    // بزرّها الخاص، فنكتفي بالرفع عند اختيار مصدر.
    if (source == null) return;
    try {
      final url = await ref.read(imageUploadServiceProvider).pickAndUpload(
            folder: 'users/${profile.uid}/avatar',
            source: source,
          );
      if (url == null) return;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(profile.uid)
          .set({'photoUrl': url}, SetOptions(merge: true));
      if (context.mounted) {
        showAppSnack(context, 'تم تحديث صورتك', type: SnackType.success);
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, 'تعذّر رفع الصورة، حاول ثانية',
            type: SnackType.error);
      }
    }
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, UserProfile profile) {
    return ListView(
      padding: EdgeInsets.symmetric(horizontal: context.pagePadding, vertical: 16),
      children: [
        // قسم صورة الملف الشخصي والاسم
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: () => _changeAvatar(context, ref, profile),
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: Colors.blue.shade100,
                      backgroundImage: profile.photoUrl.isNotEmpty
                          ? NetworkImage(profile.photoUrl)
                          : null,
                      child: profile.photoUrl.isEmpty
                          ? Text(
                              _initials(profile.fullName),
                              style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.navy),
                            )
                          : null,
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.navy,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: const Icon(Icons.camera_alt,
                          color: Colors.white, size: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                profile.fullName.isNotEmpty ? profile.fullName : 'مستخدم',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                profile.phone.isNotEmpty ? profile.phone : profile.email,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => EditProfileScreen(profile: profile),
                    ),
                  );
                },
                icon: const Icon(Icons.edit_note, size: 18, color: AppColors.primaryDark),
                label: const Text(
                  'تعديل الملف الشخصي',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // قسم الحساب
        const _SectionTitle(title: 'الحساب'),
        _SettingsGroup(
          children: [
            _SettingsTile(
              title: 'بياناتي',
              icon: Icons.person_outline,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => EditProfileScreen(profile: profile)),
                );
              },
            ),
            _SettingsTile(
              title: 'العناوين المحفوظة',
              icon: Icons.location_on_outlined,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AddressListScreen()),
                );
              },
            ),
            _SettingsTile(
              title: 'طرق الدفع',
              icon: Icons.payments_outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const PaymentMethodsScreen()),
              ),
            ),
            _SettingsTile(
              title: 'سجل المدفوعات',
              icon: Icons.history,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const PaymentHistoryScreen()),
              ),
            ),
          ],
        ),

        // قسم التفضيلات
        const _SectionTitle(title: 'التفضيلات'),
        _SettingsGroup(
          children: [
            _SettingsTile(
              title: 'الإشعارات',
              icon: Icons.notifications_none_outlined,
              trailing: Switch(
                value: ref.watch(notificationsEnabledProvider),
                onChanged: (val) =>
                    ref.read(notificationsEnabledProvider.notifier).set(val),
                activeColor: AppColors.primaryDark,
              ),
              onTap: () {
                final v = ref.read(notificationsEnabledProvider);
                ref.read(notificationsEnabledProvider.notifier).set(!v);
              },
            ),
            _SettingsTile(
              title: 'اللغة: العربية',
              icon: Icons.language,
              trailing: const Icon(Icons.translate,
                  color: AppColors.textSecondary, size: 18),
              onTap: () =>
                  showAppSnack(context, 'اللغة العربية فقط متاحة حالياً'),
            ),
          ],
        ),

        // قسم الاشتراك (لصاحب المحطة فقط)
        if (profile.accountType == AccountType.stationOwner) ...[
          const _SectionTitle(title: 'الاشتراك'),
          _SettingsGroup(
            children: [
              _SettingsTile(
                title: 'باقتي والاشتراك',
                icon: Icons.workspace_premium_outlined,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const SubscriptionScreen())),
              ),
              _SettingsTile(
                title: 'العمولات والمستحقات',
                icon: Icons.account_balance_outlined,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const OwnerFinanceScreen())),
              ),
            ],
          ),
        ],

        // قسم الدعم
        const _SectionTitle(title: 'الدعم'),
        _SettingsGroup(
          children: [
            _SettingsTile(
              title: 'مركز المساعدة',
              icon: Icons.help_outline,
              onTap: () => showAppSnack(context,
                  'للمساعدة تواصل معنا عبر «الشكاوى والدعم»'),
            ),
            _SettingsTile(
              title: 'تواصل معنا',
              icon: Icons.chat_bubble_outline,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SupportScreen())),
            ),
            _SettingsTile(
              title: 'الإعلانات',
              icon: Icons.campaign_outlined,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const AnnouncementsScreen())),
            ),
            _SettingsTile(
              title: 'الشكاوى والدعم',
              icon: Icons.build_circle_outlined,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SupportScreen())),
            ),
          ],
        ),

        // قسم القانونية
        const _SectionTitle(title: 'القانونية'),
        _SettingsGroup(
          children: [
            _SettingsTile(
              title: 'سياسة الخصوصية',
              icon: Icons.privacy_tip_outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => LegalScreen.privacy()),
              ),
            ),
            _SettingsTile(
              title: 'شروط الاستخدام',
              icon: Icons.description_outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => LegalScreen.terms()),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        
        // زر تسجيل الخروج
        ElevatedButton.icon(
          onPressed: () {
            ref.read(authRepositoryProvider).signOut();
          },
          icon: const Icon(Icons.logout, color: Colors.red),
          label: const Text(
            'تسجيل الخروج',
            style: TextStyle(
              color: Colors.red,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade50,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        
        const SizedBox(height: 12),

        // حذف الحساب — مطلوب من App Store لأي تطبيق فيه تسجيل.
        Center(
          child: TextButton.icon(
            onPressed: () => _confirmDeleteAccount(context, ref),
            icon: Icon(Icons.delete_forever_outlined,
                size: 18, color: Colors.red.shade400),
            label: Text('حذف الحساب نهائياً',
                style: TextStyle(
                    color: Colors.red.shade400,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ),
        ),

        const SizedBox(height: 8),
        const Center(
          child: Text(
            'إصدار التطبيق 1.0.4',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  /// تأكيد ثم حذف الحساب وبياناته نهائياً.
  Future<void> _confirmDeleteAccount(
      BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmAction(
      context,
      title: 'حذف الحساب نهائياً؟',
      message:
          'سيُحذف حسابك وكل بياناتك (العناوين والملف الشخصي) نهائياً ولا يمكن '
          'التراجع. هل أنت متأكد؟',
      confirmLabel: 'حذف نهائي',
      cancelLabel: 'تراجع',
      destructive: true,
      icon: Icons.delete_forever,
    );
    if (!confirmed || !context.mounted) return;

    final ok = await ref.read(accountDeletionProvider.notifier).deleteAccount();
    if (!context.mounted) return;

    if (ok) {
      showAppSnack(context, 'تم حذف حسابك', type: SnackType.success);
      // ينتقل تلقائياً لشاشة الدخول عبر مراقبة حالة المصادقة.
    } else {
      final err = ref.read(accountDeletionProvider).error;
      final needsRelogin = err.toString().contains('requires-recent-login') ||
          err.toString().contains('سجّل الدخول');
      showAppSnack(
        context,
        needsRelogin
            ? 'لأمان حسابك، سجّل الخروج ثم ادخل من جديد وأعد المحاولة.'
            : 'تعذّر حذف الحساب، حاول مرة أخرى.',
        type: SnackType.error,
      );
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, right: 8.0),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.grey,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 1, color: Colors.grey.shade100, indent: 48, endIndent: 16),
          ],
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.title,
    required this.icon,
    required this.onTap,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: AppColors.primaryDark, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      // في RTL يشير سهم التنقّل لليسار (اتجاه الدخول).
      trailing: trailing ??
          const Icon(Icons.chevron_left, color: Colors.grey, size: 20),
    );
  }
}
