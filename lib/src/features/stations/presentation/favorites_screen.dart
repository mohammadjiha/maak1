import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/app_errors.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/skeletons.dart';
import '../../auth/application/auth_providers.dart';
import '../../home/presentation/customer_shell.dart';
import '../application/favorites_provider.dart';
import '../application/location_providers.dart';
import '../application/station_providers.dart';
import '../domain/station.dart';
import 'station_detail_screen.dart';
import 'widgets/station_card.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favoriteIds = ref.watch(favoritesProvider);
    final stationsAsync = ref.watch(stationsProvider);
    // نفس مرجع المسافة المستخدم في الرئيسية (موقع الجهاز أو عنوان المستخدم).
    final origin = ref.watch(userLocationProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('المفضلة')),
      // تبقى القائمة نفسها حتى لو فرغت، فيعمل زر «تراجع» بعد إزالة الكل.
      body: stationsAsync.when(
              loading: () => const SkeletonList(count: 3),
              error: (e, _) => AppErrorView(
                error: e,
                onRetry: () => ref.invalidate(stationsProvider),
              ),
              data: (stations) {
                // نفس شرط الظهور في الرئيسية: المحطة الموقوفة أو غير الموثّقة
                // لا تظهر في المفضلة (وتعود تلقائياً عند رفع الإيقاف).
                final live = ref.watch(firebaseReadyProvider);
                final favStations = stations
                    .where((s) =>
                        favoriteIds.contains(s.id) &&
                        s.isVerified &&
                        !s.blocked &&
                        (!live || s.ownerId.isNotEmpty))
                    .toList();
                final favs = ref.read(favoritesProvider.notifier);

                return PagedList<Station>(
                  items: favStations,
                  idOf: (s) => s.id,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  empty: _buildEmptyState(context, ref),
                  itemBuilder: (context, station) => StationCard(
                    station: station,
                    distanceKm: station.distanceKmFrom(origin.lat, origin.lng),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) =>
                            StationDetailScreen(initialStation: station),
                      ),
                    ),
                  ),
                  action: ListBulkAction<Station>(
                    label: 'إزالة',
                    icon: Icons.heart_broken_outlined,
                    run: (items) => favs.removeAll(items.map((s) => s.id)),
                    undo: (items) => favs.addAll(items.map((s) => s.id)),
                    doneMessage: (n) => n == 1
                        ? 'انشالت المحطة من المفضلة'
                        : 'انشالت $n محطات من المفضلة',
                  ),
                );
              },
            ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return EmptyState(
      icon: Icons.favorite_border_rounded,
      title: 'لا توجد محطات محفوظة',
      message: 'اضغط القلب ♡ على أي محطة لتجدها هنا بسرعة في طلبك الجاي.',
      actionLabel: 'استكشف المحطات',
      actionIcon: Icons.explore_outlined,
      onAction: () => ref.read(customerTabIndexProvider.notifier).select(0),
    );
  }
}
