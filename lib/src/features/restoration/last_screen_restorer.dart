import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/persistence/screen_journal.dart';
import '../../core/ui/app_snack.dart';
import '../auth/application/auth_providers.dart';
import '../orders/application/order_providers.dart';
import '../orders/domain/order.dart';
import '../orders/presentation/order_details_screen.dart';
import '../orders/presentation/order_tracking_screen.dart';
import '../orders/presentation/owner_order_details_screen.dart';
import '../stations/application/cart_providers.dart';
import '../stations/application/station_owner_providers.dart';
import '../stations/application/station_providers.dart';
import '../stations/domain/station.dart';
import '../stations/presentation/cart_screen.dart';
import '../stations/presentation/my_carts_screen.dart';
import '../stations/presentation/product_details_screen.dart';
import '../stations/presentation/product_form_screen.dart';
import '../stations/presentation/station_detail_screen.dart';
import '../stations/presentation/station_info_form_screen.dart';
import 'pending_checkout_reconciler.dart';

/// ما تقرّر فتحه عند الاستعادة: شاشات تُفتح بالترتيب فوق الهيكل، ورسالة
/// اختيارية تشرح ما حدث (عنصر حُذف، أو طلب انتهى...).
class RestorePlan {
  const RestorePlan(this.screens, [this.message]);

  static const none = RestorePlan([]);

  final List<Widget Function()> screens;
  final String? message;
}

const kRestoreFailed = 'تعذر استعادة الصفحة السابقة';

/// مهلة كل قراءة من الخادم أثناء الاستعادة: لا نعلّق العميل على شبكة بطيئة.
const _readTimeout = Duration(seconds: 8);

/// يقرّر ما يُستعاد لـ[screen] بعد التحقق من الخادم: الحساب هو نفسه
/// (المفتاح يحمل uid)، والعنصر موجود، والمستخدم ما زال يملك الوصول إليه.
/// لا يعيد شاشة لم تعد صالحة؛ يعيد بديلاً مناسباً مع رسالة.
Future<RestorePlan> planRestore(
  ProviderReader read,
  JournalRole role,
  ScreenRef screen,
) async {
  final uid = read(authRepositoryProvider).currentUserId;
  if (uid == null) return RestorePlan.none;
  final live = read(firebaseReadyProvider);
  final stations = read(stationRepositoryProvider);

  Future<Station?> visibleStation(String? id) async {
    if (id == null || id.isEmpty) return null;
    final s = await stations.fetchStation(id).timeout(_readTimeout);
    if (s == null || !isCustomerVisible(s, live: live)) return null;
    return s;
  }

  Future<Order?> order(String? id) async {
    if (id == null || id.isEmpty) return null;
    return read(orderRepositoryProvider)
        .watchOne(id)
        .first
        .timeout(_readTimeout);
  }

  try {
    switch ((role, screen.kind)) {
      case (JournalRole.customer, ScreenKind.station):
        final s = await visibleStation(screen['station']);
        if (s == null) {
          return const RestorePlan([], '$kRestoreFailed: المحطة لم تعد متاحة.');
        }
        return RestorePlan([() => StationDetailScreen(initialStation: s)]);

      case (JournalRole.customer, ScreenKind.product):
        final s = await visibleStation(screen['station']);
        if (s == null) {
          return const RestorePlan([], '$kRestoreFailed: المحطة لم تعد متاحة.');
        }
        final products = await stations
            .fetchProducts(s.id)
            .timeout(_readTimeout);
        final p = products
            .where((p) => p.id == screen['product'] && p.published)
            .firstOrNull;
        if (p == null) {
          return RestorePlan([
            () => StationDetailScreen(initialStation: s),
          ], 'المنتج الذي كنت تشاهده لم يعد متوفراً، فرجعناك لصفحة المحطة.');
        }
        return RestorePlan([
          () => StationDetailScreen(initialStation: s),
          () => ProductDetailsScreen(
            product: p,
            stationId: s.id,
            stationName: s.name,
          ),
        ]);

      case (JournalRole.customer, ScreenKind.stationCart):
        final id = screen['station'] ?? '';
        final hasCart = read(cartProvider(id)).isNotEmpty;
        final s = await visibleStation(id);
        if (s == null) {
          // السلة نفسها تبقى في «سلتي» مع توضيح أن المحطة غير متاحة.
          return RestorePlan([
            if (hasCart) () => const MyCartsScreen(),
          ], '$kRestoreFailed: المحطة لم تعد تستقبل طلبات.');
        }
        if (!hasCart) {
          return RestorePlan([() => StationDetailScreen(initialStation: s)]);
        }
        return RestorePlan([
          () => CartScreen(station: s, openedFromStation: false),
        ]);

      case (JournalRole.customer, ScreenKind.myCarts):
        return RestorePlan([() => const MyCartsScreen()]);

      case (
        JournalRole.customer,
        ScreenKind.orderTracking || ScreenKind.orderDetails,
      ):
        final o = await order(screen['order']);
        if (o == null || o.customerId != uid) {
          return const RestorePlan([], '$kRestoreFailed: الطلب غير متاح.');
        }
        // طلب انتهى (سُلّم أو أُلغي) يُعرض بتفاصيله وحالته الحالية.
        final track =
            screen.kind == ScreenKind.orderTracking && o.status.isOpen;
        return RestorePlan([
          track
              ? () => OrderTrackingScreen(order: o)
              : () => OrderDetailsScreen(order: o),
        ]);

      case (JournalRole.owner, ScreenKind.orderDetails):
        final mine = await read(myStationProvider.future);
        final o = await order(screen['order']);
        if (mine == null || o == null || o.stationId != mine.id) {
          return const RestorePlan([], '$kRestoreFailed: الطلب غير متاح.');
        }
        return RestorePlan([() => OwnerOrderDetailsScreen(order: o)]);

      case (JournalRole.owner, ScreenKind.ownerProductForm):
        final mine = await read(myStationProvider.future);
        if (mine == null) return RestorePlan.none;
        final productId = screen['product'] ?? '';
        if (productId.isEmpty) {
          return RestorePlan([() => const ProductFormScreen()]);
        }
        final products = await stations
            .fetchProducts(mine.id)
            .timeout(_readTimeout);
        final p = products.where((p) => p.id == productId).firstOrNull;
        if (p == null) {
          return const RestorePlan(
            [],
            'المنتج الذي كنت تعدّله حُذف، فلم نفتح صفحة تعديله.',
          );
        }
        return RestorePlan([() => ProductFormScreen(product: p)]);

      case (JournalRole.owner, ScreenKind.ownerStationForm):
        final mine = await read(myStationProvider.future);
        if (mine == null) return RestorePlan.none;
        return RestorePlan([() => StationInfoFormScreen(station: mine)]);

      default:
        // نوع لا يخصّ هذا الدور: لا نفتحه أبداً.
        return RestorePlan.none;
    }
  } on TimeoutException {
    return const RestorePlan([], '$kRestoreFailed: تحقّق من الاتصال.');
  } catch (_) {
    return const RestorePlan([], kRestoreFailed);
  }
}

/// يستعيد آخر شاشة محفوظة مرة واحدة لكل حساب عند الإقلاع البارد. يُوضع
/// داخل الهيكل (بعد كل البوابات: الدخول، تأكيد البريد، الإيقاف، النوع)، فلا
/// يتخطى أي فحص صلاحية. إشعار ضغطه المستخدم يتقدّم عليه.
class LastScreenRestorer extends ConsumerStatefulWidget {
  const LastScreenRestorer({
    super.key,
    required this.role,
    required this.child,
  });

  final JournalRole role;
  final Widget child;

  @override
  ConsumerState<LastScreenRestorer> createState() => _LastScreenRestorerState();
}

class _LastScreenRestorerState extends ConsumerState<LastScreenRestorer> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  Future<void> _restore() async {
    final uid = ref.read(authRepositoryProvider).currentUserId;
    if (uid == null || !StartupIntent.handled.add(uid)) return;

    if (widget.role == JournalRole.customer) {
      // قبل أي استعادة: هل وصل طلب انقطع ردّه في الجلسة السابقة؟
      final reconciled = await reconcilePendingCheckouts(ref.read, uid);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      for (final r in reconciled) {
        if (messenger == null) break;
        showAppSnackOn(
          messenger,
          'طلبك من ${r.stationName} وصل للمحطة (رقم ${r.orderNumber}). '
          'أزلنا أصنافه من السلة، وتابعه من «طلباتي».',
          type: SnackType.success,
          duration: const Duration(seconds: 6),
        );
      }
    }

    final journal = ref.read(screenJournalProvider.notifier);
    final saved = journal.saved(widget.role);
    if (saved == null) return;
    // مهلة قصيرة تسمح لإشعار فُتح منه التطبيق بأن يسبق.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    final nav = Navigator.maybeOf(context, rootNavigator: true);
    if (nav == null) return;
    if (StartupIntent.deepLinkOpened || nav.canPop()) return;

    final plan = await planRestore(ref.read, widget.role, saved);
    if (!mounted) return;
    // تغيّر الحساب أثناء القراءة، أو فتح المستخدم شيئاً بنفسه: لا نقاطعه.
    if (ref.read(authRepositoryProvider).currentUserId != uid) return;
    if (StartupIntent.deepLinkOpened || nav.canPop()) return;
    if (plan.screens.isEmpty) await journal.forgetSaved(widget.role);
    for (final build in plan.screens) {
      unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => build())));
    }
    final message = plan.message;
    final messenger = mounted ? ScaffoldMessenger.maybeOf(context) : null;
    if (message != null && messenger != null) {
      showAppSnackOn(messenger, message, type: SnackType.info);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
