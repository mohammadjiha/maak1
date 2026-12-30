import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/storage/image_upload_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/ds.dart';
import '../../addresses/application/address_providers.dart';
import '../../home/presentation/customer_shell.dart';
import '../../orders/application/order_providers.dart';
import '../../stations/application/favorites_provider.dart';
import '../../stations/application/station_providers.dart';
import '../../../core/prefs/hidden_items.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../application/account_deletion_controller.dart';
import '../data/account_purge.dart';
import '../../alerts/application/alerts_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/presentation/change_password_screen.dart';
import '../../legal/legal_screen.dart';
import '../../payments/presentation/payment_methods_screen.dart';
import '../../payments/presentation/payment_history_screen.dart';
import '../../support/application/ticket_providers.dart';
import '../../support/presentation/support_screen.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../../subscriptions/presentation/owner_finance_screen.dart';
import '../../announcements/announcements.dart';
import '../../drivers/presentation/join_as_driver_screen.dart';
import '../../drivers/presentation/station_drivers_screen.dart';
import '../../drivers/application/driver_providers.dart';
import '../../account_type/domain/account_type.dart';
import '../application/profile_providers.dart';
import '../domain/user_profile.dart';
import 'edit_profile_screen.dart';
import '../../restoration/saved_data.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);

    return Scaffold(
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppErrorView(
          error: error,
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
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
                leading: const Icon(Icons.delete_outline_rounded,
                    color: AppColors.danger),
                title: const Text('إزالة الصورة',
                    style: TextStyle(color: AppColors.danger)),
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
    final supportUnread = ref.watch(unreadSupportCountProvider);
    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    final isCustomer = profile.accountType != AccountType.stationOwner;
    // العدّادات تطابق ما تعرضه شاشتا «طلباتي» و«المفضلة»: بلا الطلبات المنتهية
    // التي أخفاها العميل، وبلا محطات مفضّلة حُذفت من المنصّة.
    final hiddenOrders = ref.watch(hiddenItemsProvider(kHiddenCustomerOrders));
    final orderCount = ref
        .watch(myOrdersProvider)
        .value
        ?.where((o) => o.status.isOpen || !hiddenOrders.contains(o.id))
        .length;
    final favoriteIds = ref.watch(favoritesProvider);
    final stations = ref.watch(stationsProvider).value;
    final favoriteCount = stations == null
        ? favoriteIds.length
        : stations.where((st) => favoriteIds.contains(st.id)).length;

    return ListView(
      // مسافة شريط التنقّل العائم (المحتوى يمرّ خلفه).
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: [
        _ProfileHeader(
          profile: profile,
          initials: _initials(profile.fullName),
          onAvatarTap: () => _changeAvatar(context, ref, profile),
          onEdit: () => push(EditProfileScreen(profile: profile)),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isCustomer) ...[
                _QuickStats(
                  orders: orderCount,
                  favorites: favoriteCount,
                  addresses: ref.watch(addressesProvider).value?.length,
                  onOrders: () =>
                      ref.read(customerTabIndexProvider.notifier).select(1),
                  onFavorites: () =>
                      ref.read(customerTabIndexProvider.notifier).select(2),
                  onAddresses: () => push(const AddressListScreen()),
                ),
                const SizedBox(height: 4),
              ],

              const _GroupTitle('الحساب'),
              _SettingsGroup(
                children: [
                  _SettingsTile(
                    title: 'بياناتي',
                    icon: Icons.person_outline_rounded,
                    onTap: () => push(EditProfileScreen(profile: profile)),
                  ),
                  // جلسة مفتوحة لحساب جوال قديم ما إلها كلمة مرور تتغيّر.
                  if (ref.watch(authRepositoryProvider).hasPassword)
                    _SettingsTile(
                      title: 'تغيير كلمة المرور',
                      icon: Icons.password_rounded,
                      onTap: () => push(const ChangePasswordScreen()),
                    ),
                  // صاحب محطة موثّقة من قبل اشتراط التأكيد: يؤكده من هنا.
                  if (ref.watch(authRepositoryProvider).hasPassword &&
                      !ref.watch(authRepositoryProvider).isEmailVerified)
                    _SettingsTile(
                      title: 'تأكيد البريد',
                      subtitle: 'يحمي استعادة كلمة المرور',
                      icon: Icons.mark_email_read_outlined,
                      onTap: () => _confirmEmail(context, ref),
                    ),
                  // عناوين التوصيل وطرق الدفع للطلب كعميل. حساب صاحب المحطة لا
                  // يطلب من التطبيق، وموقع محطته الرسمي في «بيانات المحطة»
                  // (لا علاقة له بهذه العناوين).
                  if (isCustomer) ...[
                    _SettingsTile(
                      title: 'العناوين المحفوظة',
                      icon: Icons.place_outlined,
                      onTap: () => push(const AddressListScreen()),
                    ),
                    _SettingsTile(
                      title: 'طرق الدفع',
                      icon: Icons.account_balance_wallet_outlined,
                      onTap: () => push(const PaymentMethodsScreen()),
                    ),
                  ],
                  _SettingsTile(
                    title: 'سجل المدفوعات',
                    icon: Icons.receipt_outlined,
                    onTap: () => push(const PaymentHistoryScreen()),
                  ),
                ],
              ),

              const _GroupTitle('التفضيلات'),
              _SettingsGroup(
                children: [
                  _SettingsTile(
                    title: 'الإشعارات',
                    subtitle: 'حالة الطلبات والعروض',
                    icon: Icons.notifications_none_rounded,
                    trailing: Switch(
                      value: ref.watch(notificationsEnabledProvider),
                      onChanged: (val) => ref
                          .read(notificationsEnabledProvider.notifier)
                          .set(val),
                    ),
                    onTap: () {
                      final v = ref.read(notificationsEnabledProvider);
                      ref.read(notificationsEnabledProvider.notifier).set(!v);
                    },
                  ),
                  _SettingsTile(
                    title: 'اللغة',
                    icon: Icons.translate_rounded,
                    trailing: const Text(
                      'العربية',
                      style: TextStyle(
                          fontSize: 13, color: AppColors.textSecondary),
                    ),
                    onTap: () =>
                        showAppSnack(context, 'اللغة العربية فقط متاحة حالياً'),
                  ),
                ],
              ),

              // قسم الاشتراك (لصاحب المحطة فقط)
              if (!isCustomer) ...[
                const _GroupTitle('الاشتراك'),
                _SettingsGroup(
                  children: [
                    _SettingsTile(
                      title: 'باقتي والاشتراك',
                      icon: Icons.workspace_premium_outlined,
                      onTap: () => push(const SubscriptionScreen()),
                    ),
                    _SettingsTile(
                      title: 'العمولات والمستحقات',
                      icon: Icons.account_balance_outlined,
                      onTap: () => push(const OwnerFinanceScreen()),
                    ),
                  ],
                ),
              ],

              const _GroupTitle('التوصيل'),
              _SettingsGroup(
                children: [
                  if (isCustomer &&
                      ref.watch(myDriverStationIdProvider) != null)
                    _SettingsTile(
                      title: 'التبديل لوضع المندوب',
                      subtitle: 'طلبات التوصيل المسندة إليك',
                      icon: Icons.delivery_dining_outlined,
                      onTap: () => ref
                          .read(driverCustomerModeProvider.notifier)
                          .set(false),
                    )
                  else if (isCustomer)
                    _SettingsTile(
                      title: 'الانضمام كمندوب توصيل',
                      subtitle: 'برمز دعوة من صاحب المحطة',
                      icon: Icons.delivery_dining_outlined,
                      onTap: () => push(const JoinAsDriverScreen()),
                    )
                  else
                    _SettingsTile(
                      title: 'المندوبون',
                      subtitle: 'دعوة مندوب، إيقافه، وإسناد الطلبات',
                      icon: Icons.delivery_dining_outlined,
                      onTap: () => push(const StationDriversScreen()),
                    ),
                ],
              ),

              const _GroupTitle('الدعم'),
              _SettingsGroup(
                children: [
                  // كانت ثلاثة روابط تؤدي لنفس الشاشة؛ صارت رابطاً واحداً واضحاً.
                  _SettingsTile(
                    title: 'المساعدة والدعم',
                    subtitle: supportUnread > 0
                        ? 'عندك $supportUnread رد جديد'
                        : 'راسل فريق الدعم مباشرة',
                    icon: Icons.support_agent_rounded,
                    onTap: () => push(const SupportScreen()),
                    trailing: supportUnread > 0
                        ? Badge(
                            label: Text('$supportUnread'),
                            backgroundColor: AppColors.danger,
                            child: const Icon(Icons.chevron_left_rounded,
                                color: AppColors.textTertiary, size: 22),
                          )
                        : null,
                  ),
                  _SettingsTile(
                    title: 'الإعلانات',
                    icon: Icons.campaign_outlined,
                    onTap: () => push(const AnnouncementsScreen()),
                  ),
                ],
              ),

              const _GroupTitle('القانونية'),
              _SettingsGroup(
                children: [
                  _SettingsTile(
                    title: 'سياسة الخصوصية',
                    icon: Icons.privacy_tip_outlined,
                    onTap: () => push(LegalScreen.privacy()),
                  ),
                  _SettingsTile(
                    title: 'شروط الاستخدام',
                    icon: Icons.description_outlined,
                    onTap: () => push(LegalScreen.terms()),
                  ),
                ],
              ),

              _SettingsGroup(
                children: [
                  _SettingsTile(
                    title: 'مسح البيانات المحفوظة على الجهاز',
                    icon: Icons.cleaning_services_outlined,
                    trailing: const SizedBox.shrink(),
                    onTap: () => _confirmClearSaved(context, ref),
                  ),
                  _SettingsTile(
                    title: 'تسجيل الخروج',
                    icon: Icons.logout_rounded,
                    danger: true,
                    trailing: const SizedBox.shrink(),
                    onTap: () => _confirmSignOut(context, ref),
                  ),
                ],
              ),

              // حذف الحساب — مطلوب من App Store لأي تطبيق فيه تسجيل.
              Center(
                child: TextButton.icon(
                  onPressed: () => _confirmDeleteAccount(context, ref),
                  icon: const Icon(Icons.delete_forever_outlined, size: 18),
                  label: const Text('حذف الحساب نهائياً'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    textStyle: const TextStyle(
                        fontFamily: 'IBMPlexSansArabic',
                        fontSize: 13,
                        fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Center(
                child: Text(
                  'غيث · الإصدار 1.0.0',
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
              // مساحة لشريط التنقّل العائم.
              const SizedBox(height: 28),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmEmail(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authRepositoryProvider);
    try {
      // قد يكون فتح الرابط قبل قليل: نقرأ الحالة من الخادم أولاً.
      final confirmed = await auth.reloadEmailVerified();
      if (!confirmed) await auth.sendEmailVerification();
      if (!context.mounted) return;
      showAppSnack(
        context,
        confirmed ? 'بريدك مؤكَّد.' : 'أرسلنا رابط التأكيد إلى بريدك.',
        type: SnackType.success,
      );
    } on AuthFailure catch (e) {
      if (context.mounted) {
        showAppSnack(context, e.message, type: SnackType.error);
      }
    }
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'تسجيل الخروج؟',
      message: 'تقدر ترجع تدخل ببريدك وكلمة المرور في أي وقت.',
      confirmLabel: 'خروج',
      cancelLabel: 'تراجع',
      icon: Icons.logout_rounded,
    );
    if (!ok) return;
    await ref.read(authRepositoryProvider).signOut();
  }

  /// ينسى البريد المحفوظ والمسودات وآخر شاشة على هذا الجهاز (لا السلال).
  Future<void> _confirmClearSaved(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'مسح البيانات المحفوظة؟',
      message: 'ننسى على هذا الجهاز بريدك المحفوظ بـ«تذكرني» والمسودات غير '
          'المكتملة (طلبات ورسائل ونماذج) وآخر صفحة فتحتها. سلالك وحسابك '
          'وطلباتك تبقى كما هي.',
      confirmLabel: 'مسح',
      cancelLabel: 'تراجع',
      icon: Icons.cleaning_services_outlined,
    );
    if (!ok) return;
    await clearSavedDeviceData(ref.read);
    if (context.mounted) {
      showAppSnack(context, 'مسحنا البيانات المحفوظة على هذا الجهاز.',
          type: SnackType.success);
    }
  }

  /// تأكيد ثم حذف الحساب وبياناته نهائياً.
  Future<void> _confirmDeleteAccount(
      BuildContext context, WidgetRef ref) async {
    final isOwner = ref.read(currentProfileProvider).value?.accountType ==
        AccountType.stationOwner;
    final confirmed = await confirmAction(
      context,
      title: 'حذف الحساب نهائياً؟',
      message: 'سيُحذف حسابك نهائياً ولا يمكن التراجع، وما بتقدر تدخل فيه '
          'مرة ثانية.\n\n'
          'ينحذف: اسمك ورقمك وبريدك وعناوينك وصورك ومحادثاتك وتذاكر الدعم'
          '${isOwner ? ' ومنتجات محطتك ووثائق توثيقها' : ''}.\n'
          'يبقى للأمور المالية فقط، بدون اسمك أو رقمك أو عنوانك: الطلبات '
          'المنتهية ومبالغها وتواريخها${isOwner ? ' والعمولات والتسويات' : ''}.',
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
      final needsRelogin =
          (err is AuthFailure && err.requiresRecentLogin) ||
              err.toString().contains('سجّل الدخول');
      showAppSnack(
        context,
        err is DeletionBlocked
            ? err.message
            : needsRelogin
                ? 'لأمان حسابك، سجّل الخروج ثم ادخل من جديد وأعد المحاولة.'
                : 'تعذّر حذف الحساب، حاول مرة أخرى.',
        type: SnackType.error,
      );
    }
  }
}

/// رأس الحساب: تدرّج مائي، صورة كبيرة بشارة كاميرا، الاسم والرقم.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.initials,
    required this.onAvatarTap,
    required this.onEdit,
  });

  final UserProfile profile;
  final String initials;
  final VoidCallback onAvatarTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final contact = profile.phone.isNotEmpty ? profile.phone : profile.email;

    return Container(
      decoration: const BoxDecoration(gradient: AppGradients.header),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              context.pagePadding, 8, context.pagePadding, 20),
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      'حسابي',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'تعديل الملف الشخصي',
                    onTap: onEdit,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Semantics(
                button: true,
                label: 'تغيير الصورة الشخصية',
                child: GestureDetector(
                  onTap: onAvatarTap,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 92,
                        height: 92,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: AppShadows.md,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: AppGradients.avatar,
                            image: profile.photoUrl.isNotEmpty
                                ? DecorationImage(
                                    image: ResizeImage(NetworkImage(profile.photoUrl),
                                        width: 300),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: profile.photoUrl.isEmpty
                              ? Text(
                                  initials,
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      PositionedDirectional(
                        bottom: 2,
                        end: 0,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: const Icon(Icons.photo_camera_rounded,
                              color: Colors.white, size: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                profile.fullName.isNotEmpty ? profile.fullName : 'مستخدم غيث',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (contact.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  contact,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                      fontSize: 14, color: AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// ثلاث أرقام سريعة قابلة للضغط: الطلبات، المفضلة، العناوين.
class _QuickStats extends StatelessWidget {
  const _QuickStats({
    required this.orders,
    required this.favorites,
    required this.addresses,
    required this.onOrders,
    required this.onFavorites,
    required this.onAddresses,
  });

  final int? orders;
  final int favorites;
  final int? addresses;
  final VoidCallback onOrders;
  final VoidCallback onFavorites;
  final VoidCallback onAddresses;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, int? value, IconData icon, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Icon(icon, size: 20, color: AppColors.primary),
                const SizedBox(height: 4),
                Text(
                  value == null ? '–' : '$value',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget divider() =>
        Container(width: 1, height: 40, color: AppColors.border);

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          stat('طلباتي', orders, Icons.receipt_long_rounded, onOrders),
          divider(),
          stat('المفضلة', favorites, Icons.favorite_rounded, onFavorites),
          divider(),
          stat('العناوين', addresses, Icons.place_rounded, onAddresses),
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, top: 18, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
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
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.card,
        boxShadow: AppShadows.sm,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              const Divider(height: 1, indent: 64, endIndent: 16),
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
    this.subtitle,
    this.trailing,
    this.danger = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: danger ? AppColors.dangerSoft : AppColors.water50,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon,
                    size: 20,
                    color: danger ? AppColors.danger : AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: danger ? AppColors.danger : AppColors.textPrimary,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ),
              // في RTL يشير سهم التنقّل لليسار (اتجاه الدخول).
              trailing ??
                  const Icon(Icons.chevron_left_rounded,
                      color: AppColors.textTertiary, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}
