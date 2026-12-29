import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_providers.dart';
import 'local_store.dart';

/// الشاشات التي تستحق أن تُستعاد عند فتح التطبيق من جديد. ما ليس هنا لا
/// يُستعاد أبداً: شاشات التحقق والدخول، نوافذ النجاح والتحميل، صفحات
/// الإدارة، وأي شاشة حساسة تحتاج دخولاً جديداً.
enum ScreenKind {
  /// تفاصيل محطة. ids: station.
  station,

  /// صفحة منتج. ids: station, product.
  product,

  /// سلة محطة وإتمام طلبها. ids: station.
  stationCart,

  /// «سلتي»: كل السلال.
  myCarts,

  /// تتبّع طلب. ids: order.
  orderTracking,

  /// تفاصيل طلب. ids: order.
  orderDetails,

  /// صاحب المحطة: إضافة منتج أو تعديله. ids: product (فارغ للجديد).
  ownerProductForm,

  /// صاحب المحطة: تعديل بيانات المحطة.
  ownerStationForm,
}

/// مرجع ثابت لشاشة: نوعها ومعرّفات ما تعرضه فقط، لا لقطة من بياناتها.
/// البيانات نفسها تُقرأ من Firebase عند الاستعادة.
@immutable
class ScreenRef {
  const ScreenRef(this.kind, [this.ids = const {}]);

  final ScreenKind kind;
  final Map<String, String> ids;

  String? operator [](String key) => ids[key];

  Map<String, Object?> toJson() => {'kind': kind.name, 'ids': ids};

  static ScreenRef? fromJson(Map<String, Object?> json) {
    final kind = ScreenKind.values.asNameMap()[json['kind']];
    final ids = json['ids'];
    if (kind == null || ids is! Map) return null;
    return ScreenRef(kind, {
      for (final e in ids.entries)
        if (e.key is String && e.value is String)
          e.key as String: e.value as String,
    });
  }

  @override
  bool operator ==(Object other) =>
      other is ScreenRef && other.kind == kind && mapEquals(other.ids, ids);

  @override
  int get hashCode => Object.hash(
    kind,
    Object.hashAllUnordered(ids.entries.map((e) => '${e.key}=${e.value}')),
  );

  @override
  String toString() => 'ScreenRef(${kind.name}, $ids)';
}

/// الطرف الذي تُحفظ له الشاشة: نفس الحساب لا يستعيد شاشة عميل كصاحب محطة.
enum JournalRole { customer, owner }

/// سجل الشاشات المفتوحة الآن (مكدّس في الذاكرة)، يحفظ أعلاها على الجهاز
/// لحساب المستخدم ودوره. يُكتب عند فتح الشاشة وإغلاقها، لا عند إغلاق
/// التطبيق (قد لا يُستدعى).
class ScreenJournal extends Notifier<List<(int, JournalRole, ScreenRef)>> {
  int _next = 0;
  String? _uid;

  LocalStore get _store => ref.read(localStoreProvider);

  @override
  List<(int, JournalRole, ScreenRef)> build() {
    _uid = ref.watch(authStateProvider.select((u) => u.value));
    return const [];
  }

  /// يسجّل فتح شاشة ويعيد رمزها لإزالتها عند الإغلاق.
  int push(JournalRole role, ScreenRef screen) {
    final token = _next++;
    state = [...state, (token, role, screen)];
    _persist(role);
    return token;
  }

  void remove(int token) {
    final entry = state.where((e) => e.$1 == token).firstOrNull;
    if (entry == null) return;
    state = [
      for (final e in state)
        if (e.$1 != token) e,
    ];
    _persist(entry.$2);
  }

  /// أعلى شاشة مفتوحة لهذا الدور، أو null.
  ScreenRef? topFor(JournalRole role) {
    for (final e in state.reversed) {
      if (e.$2 == role) return e.$3;
    }
    return null;
  }

  void _persist(JournalRole role) {
    final uid = _uid;
    // بعد الخروج تُغلق الشاشات المفتوحة: لا نكتب شيئاً لحساب لم يعد مسجّلاً.
    if (uid == null || ref.read(authRepositoryProvider).currentUserId != uid) {
      return;
    }
    final top = topFor(role);
    if (top == null) {
      _store.remove(uid, StoreNamespace.lastScreen, role.name);
    } else {
      _store.write(uid, StoreNamespace.lastScreen, role.name, top.toJson());
    }
  }

  /// آخر شاشة محفوظة لـ[role] (من جلسة سابقة).
  ScreenRef? saved(JournalRole role) {
    final uid = _uid;
    if (uid == null) return null;
    final entry = _store.read(uid, StoreNamespace.lastScreen, role.name);
    return entry == null ? null : ScreenRef.fromJson(entry.data);
  }

  Future<void> forgetSaved(JournalRole role) async {
    final uid = _uid;
    if (uid != null) {
      await _store.remove(uid, StoreNamespace.lastScreen, role.name);
    }
  }
}

final screenJournalProvider =
    NotifierProvider<ScreenJournal, List<(int, JournalRole, ScreenRef)>>(
      ScreenJournal.new,
    );

/// يلفّ شاشة قابلة للاستعادة: يسجّلها في [screenJournalProvider] ما دامت
/// مفتوحة. لا يغيّر شكلها ولا سلوكها.
class TrackedScreen extends ConsumerStatefulWidget {
  const TrackedScreen({
    super.key,
    required this.role,
    required this.screen,
    required this.child,
  });

  final JournalRole role;
  final ScreenRef screen;
  final Widget child;

  @override
  ConsumerState<TrackedScreen> createState() => _TrackedScreenState();
}

class _TrackedScreenState extends ConsumerState<TrackedScreen> {
  int? _token;
  late final ScreenJournal _journal;

  @override
  void initState() {
    super.initState();
    _journal = ref.read(screenJournalProvider.notifier);
    // بعد أول إطار: تعديل مزوّد أثناء البناء ممنوع.
    scheduleMicrotask(() {
      if (mounted) _token = _journal.push(widget.role, widget.screen);
    });
  }

  @override
  void didUpdateWidget(TrackedScreen old) {
    super.didUpdateWidget(old);
    if (old.screen != widget.screen && _token != null) {
      _journal.remove(_token!);
      _token = _journal.push(widget.role, widget.screen);
    }
  }

  @override
  void dispose() {
    final token = _token;
    if (token != null) {
      // الإزالة بعد انتهاء الإطار: إغلاق شاشة يحدث أثناء تفكيك الشجرة.
      scheduleMicrotask(() => _journal.remove(token));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// هل فُتحت شاشة من إشعار في هذه الجلسة؟ الإشعار الذي ضغطه المستخدم
/// مقصود، فيتقدّم على الاستعادة التلقائية.
class StartupIntent {
  StartupIntent._();

  static bool deepLinkOpened = false;

  /// استُعيدت الشاشة (أو تقرّر ألا تُستعاد) لهذا الحساب في هذه العملية.
  /// الاستعادة للإقلاع البارد فقط: العودة من الخلفية تجد المكدّس كما هو.
  static final Set<String> handled = {};

  @visibleForTesting
  static void reset() {
    deepLinkOpened = false;
    handled.clear();
  }
}
