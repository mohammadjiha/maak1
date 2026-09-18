import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../home/presentation/customer_shell.dart';
import '../application/favorites_provider.dart';
import '../application/station_providers.dart';
import 'station_detail_screen.dart';
import 'widgets/station_card.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favoriteIds = ref.watch(favoritesProvider);
    final stationsAsync = ref.watch(stationsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('المفضلة', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: favoriteIds.isEmpty
          ? _buildEmptyState(context, ref)
          : stationsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('حدث خطأ: $e')),
              data: (stations) {
                final favStations = stations.where((s) => favoriteIds.contains(s.id)).toList();
                
                if (favStations.isEmpty) {
                  return _buildEmptyState(context, ref);
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: favStations.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final station = favStations[index];
                    return StationCard(
                      station: station,
                      distanceKm: station.distanceKmFrom(31.9539, 35.9106), // User loc
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => StationDetailScreen(initialStation: station),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // أيقونة القلب في الخلفية الزرقاء
            Container(
              width: 200,
              height: 200,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF4A90E2), Color(0xFF1B6FB7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x401B6FB7),
                    blurRadius: 30,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(Icons.favorite, color: Colors.white, size: 80),
              ),
            ),
            const SizedBox(height: 40),
            const Text(
              'لا توجد محطات محفوظة',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'لم تقم بإضافة أي محطة إلى مفضلتك بعد. ابدأ باستكشاف المحطات القريبة منك.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () {
                // العودة للرئيسية
                ref.read(customerTabIndexProvider.notifier).state = 0;
              },
              icon: const Icon(Icons.explore_outlined, color: Colors.white),
              label: const Text('استكشف المحطات', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                minimumSize: const Size(double.infinity, 54),
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => showAppSnack(context,
                  'افتح أي محطة واضغط أيقونة القلب ♥ لإضافتها إلى المفضلة'),
              child: const Text(
                'كيف أقوم بإضافة محطة للمفضلة؟',
                style: TextStyle(
                  color: AppColors.primaryDark,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
