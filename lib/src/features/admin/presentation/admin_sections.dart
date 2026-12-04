import 'package:flutter/material.dart';

import 'admin_nav.dart';
import 'sections/admin_analytics_screen.dart';
import 'sections/admin_announcements_screen.dart';
import 'sections/admin_chats_screen.dart';
import 'sections/admin_coverage_screen.dart';
import 'sections/admin_dashboard_screen.dart';
import 'sections/admin_finance_screen.dart';
import 'sections/admin_kyc_screen.dart';
import 'sections/admin_orders_screen.dart';
import 'sections/admin_payments_screen.dart';
import 'sections/admin_plans_screen.dart';
import 'sections/admin_reports_screen.dart';
import 'sections/admin_reviews_screen.dart';
import 'sections/admin_settings_screen.dart';
import 'sections/admin_stations_screen.dart';
import 'sections/admin_support_screen.dart';
import 'sections/admin_users_screen.dart';

/// الشاشة الجذرية لكل قسم.
Widget adminSectionScreen(AdminSection s) => switch (s) {
      AdminSection.dashboard => const AdminDashboardScreen(),
      AdminSection.orders => const AdminOrdersScreen(),
      AdminSection.stations => const AdminStationsScreen(),
      AdminSection.users => const AdminUsersScreen(),
      AdminSection.kyc => const AdminKycScreen(),
      AdminSection.payments => const AdminPaymentsScreen(),
      AdminSection.finance => const AdminFinanceScreen(),
      AdminSection.plans => const AdminPlansScreen(),
      AdminSection.support => const AdminSupportScreen(),
      AdminSection.chats => const AdminChatsScreen(),
      AdminSection.reviews => const AdminReviewsScreen(),
      AdminSection.reports => const AdminReportsScreen(),
      AdminSection.announcements => const AdminAnnouncementsScreen(),
      AdminSection.coverage => const AdminCoverageScreen(),
      AdminSection.analytics => const AdminAnalyticsScreen(),
      AdminSection.settings => const AdminSettingsScreen(),
    };
