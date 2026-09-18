import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../../addresses/application/address_providers.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/location_providers.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/domain/station.dart';
import '../../stations/presentation/station_detail_screen.dart';
import '../../stations/presentation/widgets/station_card.dart';
import '../../stations/presentation/widgets/stations_map.dart';

/// الشاشة الرئيسية للعميل: خريطة المحطات القريبة وقائمتها.
class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    final stationsAsync = ref.watch(stationsProvider);
    final stations = ref.watch(visibleStationsProvider);
    final origin = ref.watch(userLocationProvider);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: Column(
              children: [
                _Header(
                  name: profile?.fullName ?? '',
                  // العنوان المحفوظ يسبق عنوان التسجيل: هو وجهة التوصيل.
                  address: ref.watch(selectedAddressProvider)?.label ??
                      (profile == null
                          ? ''
                          : [profile.region, profile.city]
                              .where((part) => part.isNotEmpty)
                              .join(' — ')),
                  isLive: ref.watch(usingLiveLocationProvider),
                  onTapAddress: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AddressListScreen(),
                    ),
                  ),
                ),
                SizedBox(height: context.scale(12)),
                const _SearchBar(),
                SizedBox(height: context.scale(12)),
                const _SortChips(),
                SizedBox(height: context.scale(12)),
              ],
            ),
          ),
          Expanded(
            child: stationsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _StationsError(message: '$error'),
              data: (_) => _MapAndList(stations: stations, origin: origin),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapAndList extends ConsumerWidget {
  const _MapAndList({required this.stations, required this.origin});

  final List<Station> stations;
  final Coordinates origin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = ref.watch(partitionedStationsProvider);
    // الخريطة ثابتة والقائمة تنزلق فوقها، كما في التصميم.
    return Stack(
      children: [
        Positioned.fill(
          child: StationsMap(
            stations: stations,
            center: origin,
            onStationTap: (station) => _openStation(context, station),
            onLocateMe: () =>
                ref.read(deviceLocationProvider.notifier).refresh(),
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: 0.42,
          minChildSize: 0.16,
          maxChildSize: 0.9,
          builder: (context, controller) {
            return Container(
              decoration: const BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(color: Colors.black26, blurRadius: 16),
                ],
              ),
              child: ListView(
                controller: controller,
                padding: EdgeInsets.fromLTRB(
                  context.pagePadding,
                  12,
                  context.pagePadding,
                  24,
                ),
                children: [
                  const _SheetHandle(),
                  if (parts.nearby.isEmpty && parts.farther.isEmpty)
                    const _EmptySheet(),
                  if (parts.nearby.isNotEmpty) ...[
                    const _SheetSectionTitle('محطات قريبة منك'),
                    for (final station in parts.nearby) ...[
                      StationCard(
                        station: station,
                        distanceKm:
                            station.distanceKmFrom(origin.lat, origin.lng),
                        onTap: () => _openStation(context, station),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                  if (parts.farther.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const _SheetSectionTitle('محطات أبعد'),
                    for (final station in parts.farther) ...[
                      StationCard(
                        station: station,
                        distanceKm:
                            station.distanceKmFrom(origin.lat, origin.lng),
                        onTap: () => _openStation(context, station),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

void _openStation(BuildContext context, Station station) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => StationDetailScreen(initialStation: station),
    ),
  );
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: AppColors.dotInactive,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _SheetSectionTitle extends StatelessWidget {
  const _SheetSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          title,
          style: TextStyle(
            fontSize: context.scale(18),
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _EmptySheet extends StatelessWidget {
  const _EmptySheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          const Icon(
            Icons.water_drop_outlined,
            size: 48,
            color: AppColors.dotInactive,
          ),
          SizedBox(height: context.scale(12)),
          Text(
            'لا توجد محطات قريبة منك حالياً',
            style: TextStyle(
              fontSize: context.scale(14),
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StationsError extends StatelessWidget {
  const _StationsError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text(
              'تعذّر تحميل المحطات',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.address,
    required this.isLive,
    required this.onTapAddress,
  });

  final String name;
  final String address;

  /// المسافات محسوبة من موقع الجهاز الآن، لا من عنوان التسجيل.
  final bool isLive;

  final VoidCallback onTapAddress;

  @override
  Widget build(BuildContext context) {
    final firstName = name.split(' ').first;

    return Row(
      children: [
        const AlertsBellButton(color: AppColors.textPrimary),
        const Spacer(),
        InkWell(
          onTap: onTapAddress,
          borderRadius: BorderRadius.circular(10),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              firstName.isEmpty ? 'مرحباً' : 'مرحباً، $firstName',
              style: TextStyle(
                fontSize: context.scale(13),
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Text(
                  address,
                  style: TextStyle(
                    fontSize: context.scale(14),
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  isLive ? Icons.my_location : Icons.location_on,
                  size: 16,
                  color: isLive ? AppColors.primary : AppColors.textSecondary,
                ),
                const Icon(
                  Icons.keyboard_arrow_down,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ],
          ),
        ),
        const SizedBox(width: 10),
        const CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.cardSurface,
          child: Icon(Icons.person, color: AppColors.primary, size: 20),
        ),
      ],
    );
  }
}

class _SearchBar extends ConsumerWidget {
  const _SearchBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            onChanged: (value) =>
                ref.read(stationQueryProvider.notifier).set(value),
            decoration: InputDecoration(
              hintText: 'ابحث عن محطة أو منطقة',
              prefixIcon: const Icon(Icons.search, size: 20),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () => showAppSnack(
                context, 'رتّب المحطات من الأزرار أسفل شريط البحث'),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(Icons.tune, size: 20),
            ),
          ),
        ),
      ],
    );
  }
}

class _SortChips extends ConsumerWidget {
  const _SortChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(stationSortProvider);

    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: StationSort.values.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final sort = StationSort.values[index];
          final isSelected = sort == selected;
          return ChoiceChip(
            label: Text(sort.label),
            selected: isSelected,
            showCheckmark: false,
            onSelected: (_) =>
                ref.read(stationSortProvider.notifier).select(sort),
            backgroundColor: AppColors.surface,
            selectedColor: AppColors.primary,
            side: BorderSide(
              color: isSelected ? AppColors.primary : AppColors.border,
            ),
            labelStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected ? Colors.white : AppColors.textPrimary,
            ),
          );
        },
      ),
    );
  }
}
