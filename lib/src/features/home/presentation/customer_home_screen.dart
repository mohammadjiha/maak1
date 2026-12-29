import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/skeletons.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../../addresses/application/address_providers.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/location_providers.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/domain/station.dart';
import '../../stations/presentation/station_detail_screen.dart';
import '../../stations/presentation/widgets/cart_icon_button.dart';
import '../../stations/presentation/widgets/station_card.dart';
import '../../stations/presentation/widgets/stations_map.dart';
import 'customer_shell.dart';

/// الشاشة الرئيسية للعميل: رأس مائي (التحية والعنوان والبحث والترتيب)،
/// ثم خريطة المحطات وقائمتها المنزلقة فوقها.
class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    final stationsAsync = ref.watch(stationsProvider);
    final stations = ref.watch(visibleStationsProvider);
    final origin = ref.watch(userLocationProvider);

    return Column(
      children: [
        // رأس سماوي فاتح يذوب في خلفية الصفحة.
        Container(
          decoration: const BoxDecoration(gradient: AppGradients.header),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  context.pagePadding, 8, context.pagePadding, 12),
              child: Column(
                children: [
                  _Header(
                    name: profile?.fullName ?? '',
                    photoUrl: profile?.photoUrl ?? '',
                    // الصورة تفتح تبويب «حسابي».
                    onTapAvatar: () =>
                        ref.read(customerTabIndexProvider.notifier).select(4),
                    // وجهة التوصيل هي العنوان المحفوظ وحده (الطلب لا يُرسل
                    // بدونه)؛ بلا عنوان نعرض «اختر عنوان التوصيل» بدل منطقة
                    // التسجيل التي توهم بأن العنوان محدّد.
                    address: ref.watch(selectedAddressProvider)?.label ?? '',
                    isLive: ref.watch(usingLiveLocationProvider),
                    onTapAddress: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AddressListScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _SearchBar(),
                  const SizedBox(height: 12),
                  const _SortChips(),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: stationsAsync.when(
            loading: () => const SkeletonList(count: 4),
            error: (error, _) => AppErrorView(
              error: error,
              title: 'تعذّر تحميل المحطات',
              onRetry: () => ref.invalidate(stationsProvider),
            ),
            data: (_) => _MapAndList(stations: stations, origin: origin),
          ),
        ),
      ],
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
    // الخريطة ثابتة والقائمة تنزلق فوقها. الصفحة تمتد خلف شريط التنقّل
    // العائم، فنحسب أحجام الورقة على الجزء الظاهر فوقه.
    final navInset = floatingNavInset(context);
    return LayoutBuilder(builder: (context, constraints) {
      final h = constraints.maxHeight;
      double visible(double f) =>
          h <= navInset ? 1 : ((h - navInset) * f + navInset) / h;
      final minSize = visible(0.16);
      final initialSize = visible(0.46);
      final maxSize = visible(0.92).clamp(initialSize, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: StationsMap(
              stations: stations,
              center: origin,
              // نتتبّع موقعك الحيّ فقط وتبويب الرئيسية ظاهر.
              followMe: ref.watch(customerTabIndexProvider) == 0,
              onStationTap: (station) => _openStation(context, station),
              onLocateMe: () =>
                  ref.read(deviceLocationProvider.notifier).refresh(),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: initialSize,
            minChildSize: minSize,
            maxChildSize: maxSize,
            builder: (context, controller) {
              return Container(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: AppRadius.sheet,
                  boxShadow: AppShadows.lg,
                ),
                child: ListView(
                  controller: controller,
                  padding: EdgeInsets.fromLTRB(
                    context.pagePadding,
                    10,
                    context.pagePadding,
                    listBottomPadding(context),
                  ),
                  children: [
                    const _SheetHandle(),
                    if (parts.nearby.isEmpty && parts.farther.isEmpty)
                      const _EmptySheet(),
                    if (parts.nearby.isNotEmpty) ...[
                      SectionHeader(
                        title: 'محطات قريبة منك',
                        padding: const EdgeInsets.only(top: 4, bottom: 12),
                        actionLabel: '${parts.nearby.length} محطة',
                      ),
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
                      const SectionHeader(
                        title: 'محطات أبعد',
                        padding: EdgeInsets.only(top: 8, bottom: 12),
                      ),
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
    });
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
        width: 42,
        height: 5,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.dotInactive,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

/// حالة فراغ تميّز بين «البحث لم يجد شيئاً» و«لا محطات في منطقتك»،
/// وتعطي في كل حالة خطوة تالية واضحة.
class _EmptySheet extends ConsumerWidget {
  const _EmptySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(stationQueryProvider).trim();
    final searching = query.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(
              color: AppColors.water50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              searching ? Icons.search_off_rounded : Icons.water_drop_outlined,
              size: 40,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            searching
                ? 'ما لقينا محطة تطابق «$query»'
                : 'لا توجد محطات متاحة في منطقتك حالياً',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            searching
                ? 'جرّب اسم منطقة أو اسم محطة آخر.'
                : 'نضيف محطات جديدة باستمرار. تأكد إن عنوان التوصيل صحيح.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: searching
                ? () => ref.read(stationQueryProvider.notifier).set('')
                : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AddressListScreen(),
                      ),
                    ),
            icon: Icon(
                searching ? Icons.close_rounded : Icons.location_on_outlined,
                size: 18),
            label: Text(searching ? 'امسح البحث' : 'غيّر عنوان التوصيل'),
          ),
        ],
      ),
    );
  }
}

/// رأس الرئيسية: الصورة الشخصية — التحية وعنوان التوصيل — الجرس.
class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.photoUrl,
    required this.onTapAvatar,
    required this.address,
    required this.isLive,
    required this.onTapAddress,
  });

  final String name;
  final String photoUrl;
  final VoidCallback onTapAvatar;
  final String address;

  /// المسافات محسوبة من موقع الجهاز الآن، لا من عنوان التسجيل.
  final bool isLive;

  final VoidCallback onTapAddress;

  @override
  Widget build(BuildContext context) {
    final firstName = name.split(' ').first;

    return Row(
      children: [
        // صورة المستخدم الفعلية بإطار أبيض، وتفتح حسابه عند الضغط.
        GestureDetector(
          onTap: onTapAvatar,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.avatar,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: AppShadows.sm,
              image: photoUrl.isEmpty
                  ? null
                  : DecorationImage(
                      image: ResizeImage(NetworkImage(photoUrl), width: 160),
                      fit: BoxFit.cover),
            ),
            alignment: Alignment.center,
            child: photoUrl.isEmpty
                ? Text(
                    firstName.isEmpty ? '؟' : firstName.characters.first,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  )
                : null,
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: onTapAddress,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  Text(
                    firstName.isEmpty
                        ? 'التوصيل إلى'
                        : 'مرحباً $firstName، التوصيل إلى',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isLive ? Icons.near_me_rounded : Icons.place_rounded,
                        size: 17,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          address.isEmpty ? 'اختر عنوان التوصيل' : address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        // سلتي: كل سلال المحطات، دون دخول محطة أولاً.
        const CartIconButton(),
        const AlertsBellButton(),
      ],
    );
  }
}

/// شريط البحث: أبيض بظل خفيف بدل الحدود — يبدو عائماً فوق الرأس المائي.
class _SearchBar extends ConsumerStatefulWidget {
  const _SearchBar();

  @override
  ConsumerState<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends ConsumerState<_SearchBar> {
  late final _controller =
      TextEditingController(text: ref.read(stationQueryProvider));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // يمسح النص عند تفريغ البحث من خارج الحقل (زر «امسح البحث»).
    ref.listen<String>(stationQueryProvider, (_, next) {
      if (next.isEmpty && _controller.text.isNotEmpty) _controller.clear();
    });

    const noBorder = OutlineInputBorder(
      borderRadius: AppRadius.control,
      borderSide: BorderSide.none,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.control,
        boxShadow: AppShadows.md,
      ),
      child: TextField(
        controller: _controller,
        onChanged: (value) {
          ref.read(stationQueryProvider.notifier).set(value);
          setState(() {}); // لإظهار/إخفاء زر المسح
        },
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'ابحث عن محطة أو منطقة',
          prefixIcon: const Icon(Icons.search_rounded, size: 22),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'مسح',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _controller.clear();
                    ref.read(stationQueryProvider.notifier).set('');
                    setState(() {});
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          border: noBorder,
          enabledBorder: noBorder,
          focusedBorder: const OutlineInputBorder(
            borderRadius: AppRadius.control,
            borderSide: BorderSide(color: AppColors.primary, width: 1.4),
          ),
        ),
      ),
    );
  }
}

/// شرائح الترتيب: النشطة كحلية بنص أبيض، والباقي بيضاء.
class _SortChips extends ConsumerWidget {
  const _SortChips();

  IconData _iconFor(StationSort sort) => switch (sort) {
        StationSort.nearest => Icons.near_me_outlined,
        StationSort.topRated => Icons.star_outline_rounded,
        StationSort.cheapest => Icons.local_shipping_outlined,
      };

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
            avatar: Icon(
              _iconFor(sort),
              size: 16,
              color: isSelected ? Colors.white : AppColors.primary,
            ),
            label: Text(sort.label),
            selected: isSelected,
            onSelected: (_) =>
                ref.read(stationSortProvider.notifier).select(sort),
            side: BorderSide(
              color: isSelected ? AppColors.navy : AppColors.border,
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
