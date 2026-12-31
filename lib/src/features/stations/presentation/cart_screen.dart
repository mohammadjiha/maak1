import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../addresses/application/address_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../addresses/domain/address.dart';
import '../../addresses/presentation/address_form_screen.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../../legal/legal_screen.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/order_success_dialog.dart';
import '../application/cart_providers.dart';
import '../application/station_providers.dart';
import '../domain/order_limits.dart';
import '../domain/station.dart';
import 'station_detail_screen.dart';
import 'widgets/station_offline_banner.dart';
import '../../../core/persistence/draft_autosaver.dart';
import '../../../core/persistence/local_store.dart';
import '../../auth/application/auth_providers.dart';
import '../application/checkout_draft.dart';
import '../../../core/persistence/screen_journal.dart';

/// السلة: المنتجات، التوصيل، الملاحظات، الدفع، الملخّص، ثم زر تأكيد
/// يحمل المبلغ النهائي كي لا يتفاجأ العميل.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({
    super.key,
    required this.station,
    this.openedFromStation = true,
  });

  final Station station;

  /// فُتحت من صفحة المحطة (فالرجوع يعيد إليها)، أو من «سلتي» فـ«أضف المزيد»
  /// يفتح صفحة هذه المحطة.
  final bool openedFromStation;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _isFloorDelivery = false;
  PaymentMethod _selectedPayment = PaymentMethod.cash;

  /// رسوم التوصيل التي رآها العميل ووافق عليها. إن غيّرتها المحطة والسلة
  /// مفتوحة نعرض التغيير ونطلب موافقته قبل الطلب.
  double? _acceptedDeliveryFee;
  final _floorController = TextEditingController();
  final _notesController = TextEditingController();

  /// مسودة إتمام الطلب لهذه المحطة وهذا الحساب: تُحفظ مع كل تعديل وتعود
  /// عند فتح السلة من جديد (حتى بعد إغلاق التطبيق). لا تُرسل شيئاً بنفسها.
  late final DraftAutosaver _draft;

  /// أُعيدت مسودة محفوظة عند الفتح: نذكّر العميل بمراجعة الطلب.
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    _draft = DraftAutosaver(
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: StoreNamespace.checkoutDraft,
      id: widget.station.id,
      collect: _collectDraft,
    );
    _restoreDraft();
    _floorController.addListener(_draft.schedule);
    _notesController.addListener(_draft.schedule);
  }

  Map<String, Object?>? _collectDraft() {
    final data = CheckoutDraft(
      floorDelivery: _isFloorDelivery,
      floorNumber: _floorController.text,
      note: _notesController.text,
      payment: _selectedPayment,
      addressId: ref.read(selectedAddressProvider)?.id ?? '',
      acceptedDeliveryFee: _acceptedDeliveryFee,
    );
    return data.isEmpty ? null : data.toJson();
  }

  void _restoreDraft() {
    final saved = _draft.load();
    if (saved == null) return;
    final draft = CheckoutDraft.fromJson(saved.data);
    _isFloorDelivery = draft.floorDelivery;
    _floorController.text = draft.floorNumber;
    _notesController.text = draft.note;
    _selectedPayment = draft.payment;
    // رسوم التوصيل التي وافق عليها: إن تغيّرت منذ ذلك تظهر للمراجعة.
    _acceptedDeliveryFee = draft.acceptedDeliveryFee;
    _restored = !draft.isEmpty;
  }

  void _discardDraft() {
    _draft.discard();
    setState(() {
      _restored = false;
      _isFloorDelivery = false;
      _floorController.clear();
      _notesController.clear();
      _selectedPayment = PaymentMethod.cash;
      _acceptedDeliveryFee = null;
    });
    _draft.resume();
  }

  /// كل تعديل في الخيارات (لا النصوص: لها مستمعها).
  void _changed(VoidCallback fn) {
    setState(fn);
    _draft.schedule();
  }

  @override
  void dispose() {
    _draft.dispose();
    _floorController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.customer,
      screen: ScreenRef(ScreenKind.stationCart, {'station': widget.station.id}),
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final live =
        ref.watch(stationProvider(widget.station.id)).value ?? widget.station;
    // كل صنف بسعره الحالي في المحطة، مع ما تغيّر منذ إضافته.
    final cart = ref.watch(liveCartProvider(live.id));
    final lines = cart.lines;
    final subtotal = cart.subtotal;
    final address = ref.watch(selectedAddressProvider);
    final count = cart.count;
    final offline =
        ref.watch(stationOfflineProvider(live.id)).value ?? false;

    // رسوم هذا الطلب: صفر إن كانت كل أصنافه بتوصيل مجاني من المحطة.
    final deliveryFee = orderDeliveryFee(live, cart.orderableProducts);
    _acceptedDeliveryFee ??= live.deliveryFee;
    // تغيّر رسوم المحطة لا يعني العميل حين يكون توصيل طلبه مجانياً.
    final feeChanged = live.deliveryFee != _acceptedDeliveryFee &&
        deliveryFee == live.deliveryFee;
    // تغيّر يجب أن يراه العميل ويوافق عليه قبل الطلب.
    final needsReview = cart.hasChanges || feeChanged;

    // التوصيل للطابق: مرة للطلب، بأعلى رسوم طابق بين أصناف السلة الحالية.
    final floor = floorQuote(cart.orderableProducts);
    final floorOn = _isFloorDelivery && floor != null;
    final floorFee = floorOn ? floor.fee : 0.0;
    final missingFloor = floorOn && _floorController.text.trim().isEmpty;

    // حدود الطلب التي يضبطها صاحب المحطة (لكل منتج وللطلب كله)، بالقيم
    // الحالية في المحطة. يفرضها الخادم أيضاً.
    final violations = count == 0
        ? const <LimitViolation>[]
        : cart.limitViolations(live);
    final rules = stationOrderRules(live);
    final missingPin = address != null && !address.hasCoordinates;
    // لا رقم بديل على العنوان ولا رقم بالحساب (دخول بالبريد): المحطة لن
    // تستطيع الاتصال بالعميل، فنطلب الرقم قبل الطلب.
    final accountPhone = ref.watch(currentProfileProvider).value?.phone ?? '';
    final missingPhone =
        address != null && address.contactPhone(accountPhone).isEmpty;

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (lines.isNotEmpty)
            IconButton(
              key: const ValueKey('clear-station-cart'),
              tooltip: 'إفراغ سلة المحطة',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: 'إفراغ سلة ${live.name}؟',
                  message: 'تُحذف أصناف هذه المحطة وحدها، وتبقى سلالك من '
                      'المحطات الأخرى كما هي.',
                  confirmLabel: 'إفراغ',
                );
                if (!ok) return;
                HapticFeedback.selectionClick();
                ref.read(cartProvider(live.id).notifier).clear();
              },
            ),
        ],
        title: Column(
          children: [
            const Text('سلة المحطة'),
            Text(
              live.name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
      body: lines.isEmpty
          ? _EmptyCart(onBack: () => _continueShopping(context, live))
          : ListView(
              padding: EdgeInsets.fromLTRB(
                context.pagePadding,
                4,
                context.pagePadding,
                24,
              ),
              children: [
                if (offline) const _OfflineNotice(),
                if (_restored)
                  _RestoredDraftNotice(
                    onDismiss: () => setState(() => _restored = false),
                    onStartOver: _discardDraft,
                  ),
                if (needsReview)
                  _ChangesNotice(
                    cart: cart,
                    oldFee: feeChanged ? _acceptedDeliveryFee : null,
                    newFee: live.deliveryFee,
                    onAccept: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(cartProvider(live.id).notifier)
                          .acceptLatest(cart.lines
                              .where((l) => l.orderable)
                              .map((l) => l.current));
                      _changed(() => _acceptedDeliveryFee = live.deliveryFee);
                    },
                  ),
                if (rules.isNotEmpty || violations.isNotEmpty)
                  _OrderLimitsNotice(rules: rules, violations: violations),
                SectionHeader(
                  title: 'المنتجات',
                  padding: const EdgeInsets.only(top: 8, bottom: 10),
                  actionLabel: '+ أضف المزيد',
                  onAction: () => _continueShopping(context, live),
                ),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    children: [
                      for (var i = 0; i < lines.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _CartLineRow(stationId: live.id, item: lines[i]),
                      ],
                    ],
                  ),
                ),
                const SectionHeader(title: 'التوصيل'),
                _AddressCard(address: address, missingPhone: missingPhone),
                const SizedBox(height: 10),
                _FloorCard(
                  enabled: floorOn,
                  fee: floor?.fee,
                  onChanged: floor == null
                      ? null
                      : (v) => _changed(() => _isFloorDelivery = v),
                  onFloorChanged: () => setState(() {}),
                  controller: _floorController,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesController,
                  inputFormatters: [LengthLimitingTextInputFormatter(500)],
                  maxLines: 3,
                  minLines: 1,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'ملاحظة للسائق (اختياري)',
                    prefixIcon: Icon(Icons.edit_note_rounded),
                  ),
                ),
                const SectionHeader(title: 'طريقة الدفع'),
                _PaymentPicker(
                  selected: _selectedPayment,
                  onChanged: (m) => _changed(() => _selectedPayment = m),
                ),
                const SectionHeader(title: 'ملخّص الطلب'),
                _Totals(
                    subtotal: subtotal,
                    station: live,
                    deliveryFee: deliveryFee,
                    count: count,
                    floorFee: floorOn ? floorFee : null),
                const SizedBox(height: 14),
                // الموافقة على الشروط تمّت عند التسجيل؛ هنا تذكير برابط فقط
                // بدل مربع يجب تأشيره في كل طلب.
                Text.rich(
                  textAlign: TextAlign.center,
                  TextSpan(
                    style: const TextStyle(
                        fontSize: 12,
                        height: 1.6,
                        color: AppColors.textSecondary),
                    children: [
                      const TextSpan(text: 'بتأكيد الطلب أنت توافق على '),
                      TextSpan(
                        text: 'شروط الاستخدام وسياسة الإلغاء',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                        recognizer: TapGestureRecognizer()
                          ..onTap = () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => LegalScreen.terms()),
                              ),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: lines.isEmpty
          ? null
          : _ConfirmBar(
              station: live,
              address: address,
              total: subtotal + deliveryFee + floorFee,
              expectedDeliveryFee: deliveryFee,
              enabled:
                  !needsReview &&
                  !offline &&
                  count > 0 &&
                  live.isOpenNow &&
                      violations.isEmpty &&
                      !missingFloor &&
                      address != null &&
                      !missingPin &&
                      !missingPhone,
              floorNumber: floorOn ? _floorController.text.trim() : null,
              notesController: _notesController,
              paymentMethod: _selectedPayment,
              hint: offline
                  ? 'لا يوجد اتصال — نحتاجه لنتأكد من الأسعار الحالية'
                  : needsReview
                  ? 'غيّرت المحطة بعض التفاصيل — راجعها ووافق عليها أعلاه'
                  : !live.isOpenNow
                  ? 'المحطة مغلقة حالياً، لا يمكن الطلب'
                  : count == 0
                  ? 'لا يوجد في سلّتك صنف متوفر الآن'
                  : address == null
                      ? 'اختر عنوان التوصيل أولاً'
                      : missingPin
                          ? 'حدّد موقع البيت على الخريطة أولاً'
                          : missingPhone
                              ? 'أضف رقم هاتف للعنوان ليتواصل معك المندوب'
                              : missingFloor
                              ? 'اكتب رقم الطابق أو ألغِ التوصيل للطابق'
                              : violations.isNotEmpty
                              ? violations.first.message
                              : null,
            ),
    );
  }
}

/// شروط الطلب من المحطة قبل الإتمام، وما يخالفها في السلة الآن (بالأحمر).
class _OrderLimitsNotice extends StatelessWidget {
  const _OrderLimitsNotice({required this.rules, required this.violations});

  final List<String> rules;
  final List<LimitViolation> violations;

  @override
  Widget build(BuildContext context) {
    final blocked = violations.isNotEmpty;
    return Container(
      key: const ValueKey('order-limits-notice'),
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: blocked ? AppColors.dangerSoft : AppColors.water50,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                blocked ? Icons.error_outline : Icons.rule_rounded,
                size: 18,
                color: blocked ? AppColors.danger : AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  blocked ? 'صحّح السلة قبل الطلب' : 'شروط الطلب من المحطة',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (rules.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              rules.join(' · '),
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary, height: 1.5),
            ),
          ],
          for (final v in violations) ...[
            const SizedBox(height: 4),
            Text(
              v.message,
              style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.danger,
                  fontWeight: FontWeight.w600,
                  height: 1.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// متابعة التسوّق من نفس المحطة: رجوع لصفحتها إن فُتحت السلة منها.
extension on _CartScreenState {
  void _continueShopping(BuildContext context, Station station) {
    if (widget.openedFromStation) {
      Navigator.of(context).maybePop();
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => StationDetailScreen(initialStation: station)));
    }
  }
}

/// تنبيه أن المعروض من كاش الجهاز لانقطاع الاتصال، فلا نوحي بأنه محدّث.
/// «لديك طلب غير مكتمل»: أعدنا ما اخترته آخر مرة. لا شيء يُرسل قبل أن
/// يراجعه العميل ويضغط «تأكيد الطلب» بنفسه.
class _RestoredDraftNotice extends StatelessWidget {
  const _RestoredDraftNotice({
    required this.onDismiss,
    required this.onStartOver,
  });

  final VoidCallback onDismiss;
  final VoidCallback onStartOver;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('restored-checkout-draft'),
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.restore_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'لديك طلب غير مكتمل',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'تم حفظ تقدمك وأرجعنا اختياراتك السابقة. يرجى مراجعة الطلب قبل '
            'تأكيده؛ الأسعار والرسوم المعروضة هي الحالية في المحطة.',
            style: TextStyle(
                fontSize: 12.5, height: 1.6, color: AppColors.textSecondary),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onStartOver,
                child: const Text('البدء من جديد'),
              ),
              TextButton(
                onPressed: onDismiss,
                child: const Text('متابعة الطلب'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 8),
      child: StationOfflineBanner(),
    );
  }
}

/// ما غيّرته المحطة والسلة مفتوحة (سعر، توفر، رسوم توصيل أو طابق): نعرضه
/// صراحة ولا نطلب حتى يوافق العميل على القيم الجديدة.
class _ChangesNotice extends StatelessWidget {
  const _ChangesNotice({
    required this.cart,
    required this.oldFee,
    required this.newFee,
    required this.onAccept,
  });

  final LiveCart cart;

  /// رسوم التوصيل السابقة إن تغيّرت (null = لم تتغيّر).
  final double? oldFee;
  final double newFee;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    String money(double v) => v == 0 ? 'مجاني' : '${v.toStringAsFixed(2)} د.أ';
    final changed = cart.lines.where((l) => l.change != CartLineChange.none);
    final gone = changed.where((l) => !l.orderable).length;
    final repriced = changed.length - gone;
    final parts = [
      if (repriced > 0) 'تغيّر سعر $repriced من أصناف سلّتك',
      if (gone > 0) '$gone لم يعد متوفراً وسيُحذف',
      if (oldFee != null)
        'رسوم التوصيل صارت ${money(newFee)} بدل ${money(oldFee!)}',
    ];
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: AppRadius.control,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.update_rounded,
                  color: AppColors.warning, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'غيّرت المحطة بعض التفاصيل: ${parts.join('، ')}. المجموع '
                  'تحت بالقيم الجديدة.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.warningInk,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: onAccept,
              child: const Text('موافق على القيم الجديدة'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartLineRow extends ConsumerWidget {
  const _CartLineRow({required this.stationId, required this.item});

  final String stationId;
  final LiveCartLine item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cartProvider(stationId).notifier);
    // الاسم والصورة والسعر كما هي الآن في المحطة.
    final product = item.current;
    final line = item.line;

    void setQty(int value) {
      // حدود الكمية من المنتج الحالي في المحطة: «+» من الحد الأقصى ممنوع،
      // و«−» تحت الحد الأدنى يحذف الصنف.
      final next = adjustQuantity(product, line.quantity, value,
          hardMax: kMaxLineQuantity);
      if (next == null) {
        showAppSnack(context, maxQuantityMessage(product),
            type: SnackType.error);
        return;
      }
      HapticFeedback.selectionClick();
      // تعديل الكمية لا يعتمد سعراً جديداً لم يوافق عليه العميل بعد.
      notifier.setQuantity(line.product, next);
    }

    final rule = productQuantityRule(product);

    final note = switch (item.change) {
      CartLineChange.removed => 'لم يعد متوفراً في المحطة',
      CartLineChange.unavailable => 'غير متوفر حالياً',
      CartLineChange.price =>
        'تغيّر السعر من ${line.product.price.toStringAsFixed(2)} إلى '
            '${product.price.toStringAsFixed(2)} د.أ للقطعة',
      CartLineChange.floor => 'تغيّرت رسوم التوصيل للطابق',
      CartLineChange.delivery => product.freeShipping
          ? 'صار بتوصيل مجاني'
          : 'لم يعد بتوصيل مجاني',
      CartLineChange.none => null,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          WaterThumb(imageUrl: product.imageUrl, size: 56, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.orderable
                      ? '${item.total.toStringAsFixed(2)} د.أ'
                      : 'لن يدخل الطلب',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: item.orderable
                        ? AppColors.navy
                        : AppColors.textSecondary,
                  ),
                ),
                if (rule.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    rule,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (note != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    note,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warningInk,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _Stepper(quantity: line.quantity, onChanged: setQty),
        ],
      ),
    );
  }
}

/// نفس عدّاد بطاقة المنتج: ناقص (أو حذف عند 1)، العدد، زائد ممتلئ.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.quantity, required this.onChanged});

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: quantity <= 1
                ? Icons.delete_outline_rounded
                : Icons.remove_rounded,
            tooltip: quantity <= 1 ? 'حذف من السلة' : 'إنقاص',
            danger: quantity <= 1,
            onTap: () => onChanged(quantity - 1),
          ),
          SizedBox(
            width: 30,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppColors.navy,
              ),
            ),
          ),
          _StepButton(
            icon: Icons.add_rounded,
            tooltip: 'زيادة',
            filled: true,
            onTap: () => onChanged(quantity + 1),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 38,
            height: 36,
            child: Icon(
              icon,
              size: 19,
              color: filled
                  ? Colors.white
                  : (danger ? AppColors.danger : AppColors.primaryDark),
            ),
          ),
        ),
      ),
    );
  }
}

/// مربّع أيقونة ملوّن خفيف — يتكرّر في بطاقات التوصيل والدفع.
class _IconSquare extends StatelessWidget {
  const _IconSquare({
    required this.icon,
    this.bg = AppColors.water50,
    this.fg = AppColors.primary,
  });

  final IconData icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: fg, size: 22),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.address, this.missingPhone = false});

  final Address? address;
  final bool missingPhone;

  @override
  Widget build(BuildContext context) {
    final missingPin = address != null && !address!.hasCoordinates;
    final problem = address == null || missingPin || missingPhone;

    // عنوان ناقص (بلا دبوس أو بلا رقم): نفتح نموذج تعديله مباشرة.
    void open() => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => missingPin || missingPhone
                ? AddressFormScreen(existing: address)
                : const AddressListScreen(),
          ),
        );

    return AppCard(
      onTap: open,
      borderColor: problem ? AppColors.danger.withValues(alpha: 0.35) : null,
      child: Row(
        children: [
          _IconSquare(
            icon: problem ? Icons.wrong_location_outlined : Icons.place_rounded,
            bg: problem ? AppColors.dangerSoft : AppColors.water50,
            fg: problem ? AppColors.danger : AppColors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: address == null
                ? const Text(
                    'اختر عنوان التوصيل',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'التوصيل إلى · ${address!.label}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        address!.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (missingPin || missingPhone) ...[
                        const SizedBox(height: 4),
                        Text(
                          missingPin
                              ? 'موقع البيت غير محدّد على الخريطة — لازم تحدّده ليعرف المندوب وين يوصل.'
                              : 'ما في رقم هاتف — أضفه للعنوان ليتصل فيك المندوب.',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: AppColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(width: 8),
          Text(
            address == null
                ? 'اختيار'
                : missingPin
                    ? 'حدّد الموقع'
                    : missingPhone
                        ? 'أضف الرقم'
                        : 'تغيير',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloorCard extends StatelessWidget {
  const _FloorCard({
    required this.enabled,
    required this.fee,
    required this.onChanged,
    required this.onFloorChanged,
    required this.controller,
  });

  final bool enabled;

  /// رسوم الطابق للطلب؛ null = لا صنف في السلة يدعم التوصيل للطابق.
  final double? fee;
  final ValueChanged<bool>? onChanged;
  final VoidCallback onFloorChanged;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final subtitle = fee == null
        ? 'منتجات سلّتك لا تشمل التوصيل للطابق'
        : fee == 0
            ? 'يطلع المندوب الطلب لباب البيت · مجاناً'
            : 'يطلع المندوب الطلب لباب البيت · '
                '+${fee!.toStringAsFixed(2)} د.أ للطلب';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      onTap: onChanged == null ? null : () => onChanged!(!enabled),
      child: Column(
        children: [
          Row(
            children: [
              const _IconSquare(icon: Icons.stairs_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'توصيل للطوابق',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(value: enabled, onChanged: onChanged),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: enabled
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 6, 4),
                    child: TextField(
                      controller: controller,
                      onChanged: (_) => onFloorChanged(),
                      decoration: const InputDecoration(
                        hintText: 'رقم الطابق',
                        isDense: true,
                        prefixIcon: Icon(Icons.apartment_rounded, size: 20),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// بلاطتا دفع جنباً إلى جنب (نقداً / بطاقة عند الاستلام).
class _PaymentPicker extends StatelessWidget {
  const _PaymentPicker({required this.selected, required this.onChanged});

  final PaymentMethod selected;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _PayTile(
                icon: Icons.payments_outlined,
                title: 'نقداً',
                subtitle: 'عند الاستلام',
                selected: selected == PaymentMethod.cash,
                onTap: () => onChanged(PaymentMethod.cash),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PayTile(
                icon: Icons.credit_card_rounded,
                title: 'بطاقة (POS)',
                subtitle: 'عند الاستلام',
                selected: selected == PaymentMethod.pos,
                onTap: () => onChanged(PaymentMethod.pos),
              ),
            ),
          ],
        ),
        // الطرق غير المتاحة بعد لا تُعرض كخيارات معطّلة تزحم الشاشة.
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 14, color: AppColors.textTertiary),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الدفع بالمحفظة والبطاقة أونلاين قريباً.',
                  style:
                      TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PayTile extends StatelessWidget {
  const _PayTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? AppColors.water50 : AppColors.surface,
          borderRadius: AppRadius.card,
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.6,
          ),
          boxShadow: selected ? null : AppShadows.sm,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            borderRadius: AppRadius.card,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _IconSquare(
                        icon: icon,
                        bg: selected ? AppColors.surface : AppColors.water50,
                      ),
                      const Spacer(),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: selected
                            ? AppColors.primary
                            : AppColors.dotInactive,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({
    required this.subtotal,
    required this.station,
    required this.deliveryFee,
    required this.count,
    this.floorFee,
  });

  final double subtotal;
  final Station station;

  /// رسوم توصيل هذا الطلب (صفر إن كانت كل أصنافه بتوصيل مجاني).
  final double deliveryFee;
  final int count;

  /// رسوم الطابق إن اختارها العميل (null = بلا توصيل للطابق).
  final double? floorFee;

  @override
  Widget build(BuildContext context) {
    final total = subtotal + deliveryFee + (floorFee ?? 0);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _Row(label: 'المنتجات ($count)', value: subtotal),
          const SizedBox(height: 10),
          _Row(
            label: 'رسوم التوصيل',
            value: deliveryFee,
            freeWhenZero: true,
          ),
          if (floorFee != null) ...[
            const SizedBox(height: 10),
            _Row(
              label: 'التوصيل للطابق',
              value: floorFee!,
              freeWhenZero: true,
            ),
          ],
          const SizedBox(height: 10),
          _Row(
            label: 'وقت الوصول المتوقّع',
            text: '${station.etaMinFrom}–${station.etaMinTo} دقيقة',
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          _Row(label: 'الإجمالي', value: total, emphasized: true),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    this.value = 0,
    this.text,
    this.emphasized = false,
    this.freeWhenZero = false,
  });

  final String label;
  final double value;

  /// نص جاهز بدل المبلغ (مثل وقت الوصول).
  final String? text;
  final bool emphasized;
  final bool freeWhenZero;

  @override
  Widget build(BuildContext context) {
    final isFree = text == null && freeWhenZero && value == 0;
    final labelStyle = TextStyle(
      fontSize: emphasized ? 16 : 13.5,
      fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
      color: emphasized ? AppColors.textPrimary : AppColors.textSecondary,
    );

    return Row(
      children: [
        Text(label, style: labelStyle),
        const Spacer(),
        Text(
          text ?? (isFree ? 'مجاني' : '${value.toStringAsFixed(2)} د.أ'),
          style: TextStyle(
            fontSize: emphasized ? 18 : 13.5,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
            color: isFree
                ? AppColors.successInk
                : (emphasized ? AppColors.navy : AppColors.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _ConfirmBar extends ConsumerWidget {
  const _ConfirmBar({
    required this.station,
    required this.address,
    required this.total,
    required this.enabled,
    required this.floorNumber,
    required this.notesController,
    required this.paymentMethod,
    required this.expectedDeliveryFee,
    this.hint,
  });

  /// رسوم التوصيل التي يعرضها الملخّص ووافق عليها العميل.
  final double expectedDeliveryFee;
  final Station station;
  final Address? address;
  final double total;
  final bool enabled;
  final String? floorNumber;

  // المتحكّم لا نصّه: الكتابة في الحقل لا تعيد بناء الشاشة، فالنص الممرَّر وقت
  // البناء كان يُرسل الطلب بلا الملاحظة.
  final TextEditingController notesController;
  final PaymentMethod paymentMethod;
  final String? hint;

  Future<void> _submit(BuildContext context, WidgetRef ref) async {
    final order = await ref.read(placeOrderProvider.notifier).submit(
          station: station,
          address: address!,
          floorNumber: floorNumber,
          note: notesController.text,
          discount: 0.0,
          paymentMethod: paymentMethod,
          expectedDeliveryFee: expectedDeliveryFee,
        );

    if (!context.mounted) return;

    if (order == null) {
      showAppSnack(
        context,
        'تعذّر إرسال الطلب. ${friendlyError(ref.read(placeOrderProvider).error)}',
        type: SnackType.error,
      );
      return;
    }

    HapticFeedback.mediumImpact();
    OrderSuccessDialog.show(context, order: order);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSending = ref.watch(placeOrderProvider).isLoading;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x140F4C81),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              context.pagePadding, 12, context.pagePadding, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hint != null) ...[
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          size: 16, color: AppColors.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hint!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.warningInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              ElevatedButton(
                onPressed:
                    enabled && !isSending ? () => _submit(context, ref) : null,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.control),
                ),
                child: isSending
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'تأكيد طلب المحطة · ${total.toStringAsFixed(2)} د.أ',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: AppColors.water50,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.shopping_basket_outlined,
                  size: 44, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            const Text(
              'لم تضف منتجات من هذه المحطة بعد',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'سلالك من المحطات الأخرى محفوظة في «سلتي».',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            OutlinedButton(
              onPressed: onBack,
              child: const Text('تسوّق من المحطة'),
            ),
          ],
        ),
      ),
    );
  }
}
