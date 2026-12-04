import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/change_password_screen.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/ds.dart';
import '../../auth/application/auth_providers.dart';
import '../application/admin_providers.dart';
import 'admin_nav.dart';
import 'admin_sections.dart';
import 'widgets/admin_ui.dart';

/// لوحة السوبر أدمن داخل التطبيق (وعلى الويب): نفس الأقسام والصلاحيات
/// بتخطيط يناسب الشاشة.
class AdminHome extends ConsumerWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return isWideAdmin(context) ? const _WideLayout() : const _MobileLayout();
  }
}

// ـــــــــ الجوال: أربعة تبويبات + «المزيد» ـــــــــ

class _MobileLayout extends ConsumerWidget {
  const _MobileLayout();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(adminTabProvider);
    final attention = ref.watch(adminAttentionProvider);

    return Scaffold(
      // المحتوى يمرّ خلف الشريط العائم فيبقى ما حوله شفافاً.
      extendBody: true,
      body: IndexedStack(
        index: index,
        children: [
          for (final s in adminMobileTabs) adminSectionScreen(s),
          const AdminMoreScreen(),
        ],
      ),
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: index,
        onSelected: (v) => ref.read(adminTabProvider.notifier).select(v),
        items: [
          const FloatingNavItem(
            icon: Icons.space_dashboard_outlined,
            activeIcon: Icons.space_dashboard_rounded,
            label: 'القيادة',
          ),
          const FloatingNavItem(
            icon: Icons.receipt_long_outlined,
            activeIcon: Icons.receipt_long_rounded,
            label: 'الطلبات',
          ),
          FloatingNavItem(
            icon: Icons.storefront_outlined,
            activeIcon: Icons.storefront_rounded,
            label: 'المحطات',
            badge: attention.pendingKyc,
          ),
          const FloatingNavItem(
            icon: Icons.groups_outlined,
            activeIcon: Icons.groups_rounded,
            label: 'المستخدمون',
          ),
          FloatingNavItem(
            icon: Icons.apps_outlined,
            activeIcon: Icons.apps_rounded,
            label: 'المزيد',
            badge: attention.total,
          ),
        ],
      ),
    );
  }
}

/// «المزيد»: حساب المشرف + كل الأقسام كشبكة بشارات + الخروج.
class AdminMoreScreen extends ConsumerWidget {
  const AdminMoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attention = ref.watch(adminAttentionProvider);
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    final sections = AdminSection.values
        .where((s) => !adminMobileTabs.contains(s))
        .toList();

    return AdminPage(
      title: 'كل الأقسام',
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [AppColors.navy, AppColors.primaryDark],
            ),
            borderRadius: AppRadius.card,
            boxShadow: AppShadows.primaryGlow,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.admin_panel_settings_rounded,
                    color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('المشرف العام',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                    if (email.isNotEmpty)
                      Text(email,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12.5)),
                  ],
                ),
              ),
              const StatusBadge(
                label: 'كل الصلاحيات',
                tone: BadgeTone.success,
                icon: Icons.verified_rounded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 600 ? 4 : 3;
          return GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              for (final s in sections)
                _SectionTile(
                  section: s,
                  badge: s.badge(attention),
                  onTap: () => openAdminSection(context, ref, s),
                ),
            ],
          );
        }),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ChangePasswordScreen())),
          icon: const Icon(Icons.password_rounded),
          label: const Text('تغيير كلمة المرور'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => runAdminAction(
            context,
            () => ref.read(authRepositoryProvider).signOut(),
            success: 'تم تسجيل الخروج',
            confirmTitle: 'تسجيل الخروج؟',
            confirmMessage: 'ستخرج من لوحة المشرف على هذا الجهاز.',
            confirmLabel: 'خروج',
            destructive: true,
            confirmIcon: Icons.logout_rounded,
          ),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('تسجيل الخروج'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            minimumSize: const Size.fromHeight(50),
          ),
        ),
      ],
    );
  }
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({
    required this.section,
    required this.badge,
    required this.onTap,
  });

  final AdminSection section;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: IconSquare(section.icon, size: 46)),
              const SizedBox(height: 8),
              Text(
                section.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          if (badge > 0)
            PositionedDirectional(top: 0, end: 0, child: CountBadge(badge)),
        ],
      ),
    );
  }
}

// ـــــــــ الشاشات العريضة (ويب/تابلت): قائمة جانبية ـــــــــ

class _WideLayout extends ConsumerWidget {
  const _WideLayout();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(adminSectionProvider);
    final attention = ref.watch(adminAttentionProvider);

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 260,
            color: AppColors.navy,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  Image.asset('assets/images/logo.png',
                      height: 56,
                      errorBuilder: (_, _, _) => const Icon(
                          Icons.water_drop_rounded,
                          color: Colors.white,
                          size: 40)),
                  const SizedBox(height: 6),
                  const Text('لوحة تحكم المسؤول',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      children: [
                        for (final s in AdminSection.values)
                          _SideItem(
                            section: s,
                            selected: s == current,
                            badge: s.badge(attention),
                            onTap: () => ref
                                .read(adminSectionProvider.notifier)
                                .select(s),
                          ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white24, height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded,
                        color: Color(0xFFFF8A8A)),
                    title: const Text('تسجيل الخروج',
                        style: TextStyle(color: Color(0xFFFF8A8A))),
                    onTap: () => ref.read(authRepositoryProvider).signOut(),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(current),
              child: adminSectionScreen(current),
            ),
          ),
        ],
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.section,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final AdminSection section;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(section.icon,
                    size: 20,
                    color: selected ? Colors.white : Colors.white70),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(section.label,
                      style: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500)),
                ),
                CountBadge(badge, color: AppColors.warning),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
