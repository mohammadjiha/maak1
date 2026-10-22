import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'app_dialogs.dart';
import 'app_snack.dart';
import 'ds.dart';

/// حجم الدفعة: تُعرض أول 5 عناصر، وكل اقتراب من نهاية القائمة يضيف 5.
const kPageStep = 5;

/// إجراء على عناصر القائمة (حذف أو إخفاء): على عنصر واحد بالسحب الجانبي،
/// أو على عدة عناصر بالتحديد (ضغطة مطوّلة أو زر «تحديد»).
class ListBulkAction<T> {
  const ListBulkAction({
    required this.run,
    this.label = 'حذف',
    this.icon = Icons.delete_outline_rounded,
    this.canSelect,
    this.confirmTitle,
    this.confirmMessage,
    this.confirmLabel,
    this.undo,
    this.doneMessage,
    this.swipe = true,
  });

  /// ينفّذ الإجراء على العناصر المختارة.
  final Future<void> Function(List<T> items) run;

  /// نص زر الإجراء («حذف»، «إخفاء»...).
  final String label;
  final IconData icon;

  /// هل يمكن تحديد هذا العنصر؟ (مثلاً الطلبات المنتهية فقط). null = الكل.
  final bool Function(T item)? canSelect;

  /// عنوان ونص نافذة التأكيد حسب العدد. null = بلا تأكيد (إجراء قابل للتراجع).
  final String Function(int count)? confirmTitle;
  final String Function(int count)? confirmMessage;
  final String? confirmLabel;

  /// تراجع اختياري يظهر كزر في التنبيه بعد التنفيذ.
  final Future<void> Function(List<T> items)? undo;

  /// رسالة النجاح حسب العدد.
  final String Function(int count)? doneMessage;

  /// السماح بالسحب الجانبي لعنصر واحد.
  final bool swipe;

  bool selectable(T item) => canSelect?.call(item) ?? true;
}

/// يخبر عناصر القائمة أنها داخل [PagedList] (القائمة تدير المسافات بينها)،
/// فتلغي البطاقات هامشها السفلي الخاص.
class PagedItemScope extends InheritedWidget {
  const PagedItemScope({super.key, required super.child});

  static bool inList(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PagedItemScope>() != null;

  @override
  bool updateShouldNotify(PagedItemScope oldWidget) => false;
}

/// قائمة موحّدة سريعة لكل القوائم الطويلة في التطبيق:
/// - تبني العناصر الظاهرة فقط، وتعرض 5 ثم 5 كلما اقترب التمرير من النهاية.
/// - تدعم «تحميل المزيد» من الخادم عبر [hasMore] و[onLoadMore].
/// - تحديد متعدد وحذف/إخفاء جماعي مع شريط إجراءات، وسحب جانبي لعنصر واحد.
/// - تترك مسافة شريط التنقّل العائم تلقائياً.
///
/// تحتاج ارتفاعاً محدوداً (جسم Scaffold أو داخل Expanded).
class PagedList<T> extends StatefulWidget {
  const PagedList({
    super.key,
    required this.items,
    required this.idOf,
    required this.itemBuilder,
    this.header = const [],
    this.empty,
    this.pageStep = kPageStep,
    this.spacing = 12,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 0),
    this.bottomExtra = 24,
    this.onRefresh,
    this.action,
    this.resetKey,
    this.countLabel,
    this.hasMore = false,
    this.onLoadMore,
    this.maxWidth,
  });

  /// كل العناصر بعد التصفية (العرض يتدرّج عليها).
  final List<T> items;
  final String Function(T item) idOf;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// عناصر ثابتة أعلى القائمة تتحرك معها (ملخّص، تبويبات، فلاتر...).
  final List<Widget> header;

  /// ما يظهر مكان العناصر عندما تكون القائمة فارغة.
  final Widget? empty;
  final int pageStep;
  final double spacing;

  /// الحشوة الجانبية والعلوية (الحشوة السفلية تُحسب تلقائياً).
  final EdgeInsets padding;

  /// مسافة إضافية أسفل آخر عنصر فوق شريط التنقّل/حافة الشاشة.
  final double bottomExtra;
  final Future<void> Function()? onRefresh;
  final ListBulkAction<T>? action;

  /// تغييره (تبويب/فلتر/بحث) يعيد القائمة لأول 5 ويلغي التحديد.
  final Object? resetKey;

  /// نص العدد فوق القائمة، مثل `(n) => '$n طلب'`.
  final String Function(int count)? countLabel;

  /// يوجد المزيد على الخادم بعد آخر عنصر محمّل.
  final bool hasMore;
  final VoidCallback? onLoadMore;

  /// أقصى عرض للمحتوى على الشاشات العريضة.
  final double? maxWidth;

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

class _PagedListState<T> extends State<PagedList<T>> {
  final _scroll = ScrollController();
  late int _visible = widget.pageStep;
  final Set<String> _selected = {};
  final Set<String> _removed = {};
  bool _selecting = false;
  bool _busy = false;
  bool _remoteRequested = false;
  bool _checkScheduled = false;
  bool _growing = false;

  @override
  void didUpdateWidget(covariant PagedList<T> old) {
    super.didUpdateWidget(old);
    if (widget.resetKey != old.resetKey) {
      _visible = widget.pageStep;
      _selected.clear();
      _selecting = false;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    if (widget.items.length != old.items.length ||
        widget.hasMore != old.hasMore) {
      _remoteRequested = false;
    }
    // ننسى العناصر المحذوفة محلياً بعد اختفائها فعلاً من المصدر، ونزيل من
    // التحديد ما لم يعد موجوداً.
    final ids = {for (final i in widget.items) widget.idOf(i)};
    _removed.removeWhere((id) => !ids.contains(id));
    _selected.removeWhere((id) => !ids.contains(id));
    if (_selecting && _selected.isEmpty && _selectableCount() == 0) {
      _selecting = false;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<T> get _list => _removed.isEmpty
      ? widget.items
      : widget.items
          .where((i) => !_removed.contains(widget.idOf(i)))
          .toList(growable: false);

  int _selectableCount() {
    final a = widget.action;
    if (a == null) return 0;
    return _list.where(a.selectable).length;
  }

  // ـــــــــ التحميل التدريجي ـــــــــ

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400) {
      _loadMore();
    }
    return false;
  }

  void _loadMore() {
    // دفعة واحدة لكل إطار مهما تكرّرت إشعارات التمرير.
    if (_growing) return;
    final total = _list.length;
    if (_visible < total) {
      _growing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _growing = false);
      setState(() => _visible += widget.pageStep);
    } else if (widget.hasMore && !_remoteRequested && widget.onLoadMore != null) {
      _remoteRequested = true;
      // نعرض كل ما يصل من الدفعة القادمة.
      _visible = total + widget.pageStep;
      widget.onLoadMore!();
    }
  }

  /// إن لم تملأ العناصر الشاشة نحمّل الدفعة التالية تلقائياً.
  void _scheduleFillCheck() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.hasContentDimensions && p.extentAfter < 400) _loadMore();
    });
  }

  // ـــــــــ التحديد ـــــــــ

  void _startSelection([String? id]) {
    setState(() {
      _selecting = true;
      if (id != null) _selected.add(id);
    });
  }

  void _exitSelection() {
    if (!_selecting && _selected.isEmpty) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _toggleAll() {
    final a = widget.action!;
    final all = {
      for (final i in _list)
        if (a.selectable(i)) widget.idOf(i),
    };
    setState(() {
      if (_selected.length >= all.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(all);
      }
    });
  }

  Future<bool> _confirm(int count) async {
    final a = widget.action!;
    if (a.confirmTitle == null) return true;
    return confirmAction(
      context,
      title: a.confirmTitle!(count),
      message: a.confirmMessage?.call(count) ?? 'لا يمكن التراجع عن هذا الإجراء.',
      confirmLabel: a.confirmLabel ?? a.label,
      icon: a.icon,
    );
  }

  Future<void> _runSelected() async {
    final items =
        _list.where((i) => _selected.contains(widget.idOf(i))).toList();
    if (items.isEmpty) return;
    if (!await _confirm(items.length)) return;
    await _run(items);
  }

  Future<void> _run(List<T> items) async {
    final a = widget.action!;
    final ids = {for (final i in items) widget.idOf(i)};
    // نحفظ الـ messenger قبل الانتظار: قد تفرغ القائمة وتُستبدل بعد التنفيذ.
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _removed.addAll(ids);
      _busy = true;
    });
    try {
      await a.run(items);
      if (mounted) {
        setState(() {
          _selecting = false;
          _selected.clear();
        });
      }
      showAppSnackOn(
        messenger,
        a.doneMessage?.call(items.length) ?? 'تم',
        type: SnackType.success,
        duration: Duration(seconds: a.undo != null ? 5 : 3),
        actionLabel: a.undo != null ? 'تراجع' : null,
        onAction: a.undo == null
            ? null
            : () async {
                await a.undo!(items);
                if (mounted) setState(() => _removed.removeAll(ids));
              },
      );
    } catch (_) {
      if (mounted) setState(() => _removed.removeAll(ids));
      showAppSnackOn(messenger, 'تعذّر تنفيذ العملية، حاول مرة ثانية',
          type: SnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ـــــــــ البناء ـــــــــ

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final shown = list.length > _visible ? list.sublist(0, _visible) : list;
    final more = list.length > shown.length || widget.hasMore;
    final action = widget.action;
    final selectable = action == null ? 0 : list.where(action.selectable).length;
    final showCountRow = !_selecting &&
        list.isNotEmpty &&
        (widget.countLabel != null || (action != null && selectable > 0));
    final bottom = listBottomPadding(context, widget.bottomExtra);
    final pad = widget.padding;

    if (more) _scheduleFillCheck();

    Widget scroll = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (widget.header.isNotEmpty || showCountRow)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad.left, pad.top, pad.right, 0),
              sliver: SliverList.list(children: [
                ...widget.header,
                if (showCountRow)
                  _CountRow(
                    label: widget.countLabel?.call(list.length),
                    onSelect: action != null && selectable > 0
                        ? () => _startSelection()
                        : null,
                  ),
              ]),
            ),
          if (list.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.only(bottom: bottom),
                child: widget.empty ?? const SizedBox.shrink(),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                  pad.left,
                  widget.header.isEmpty && !showCountRow ? pad.top : 0,
                  pad.right,
                  bottom),
              sliver: SliverList.builder(
                itemCount: shown.length + (more ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i >= shown.length) return const _LoadingMore();
                  final item = shown[i];
                  final id = widget.idOf(item);
                  return Padding(
                    key: ValueKey('paged_$id'),
                    padding: EdgeInsets.only(bottom: widget.spacing),
                    child: PagedItemScope(child: _wrap(context, item, id)),
                  );
                },
              ),
            ),
        ],
      ),
    );

    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(onRefresh: widget.onRefresh!, child: scroll);
    }
    if (widget.maxWidth != null) {
      scroll = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxWidth!),
          child: scroll,
        ),
      );
    }

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitSelection();
      },
      child: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: _selecting && action != null
                ? _SelectionBar(
                    count: _selected.length,
                    allSelected:
                        selectable > 0 && _selected.length >= selectable,
                    busy: _busy,
                    label: action.label,
                    icon: action.icon,
                    onClose: _exitSelection,
                    onToggleAll: _toggleAll,
                    onRun: _selected.isEmpty || _busy ? null : _runSelected,
                  )
                : const SizedBox(width: double.infinity),
          ),
          Expanded(child: scroll),
        ],
      ),
    );
  }

  Widget _wrap(BuildContext context, T item, String id) {
    final child = widget.itemBuilder(context, item);
    final action = widget.action;
    if (action == null) return child;
    final can = action.selectable(item);

    if (_selecting) {
      final sel = _selected.contains(id);
      return Opacity(
        opacity: can ? 1 : 0.45,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: can ? () => _toggle(id) : null,
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 24,
                height: 24,
                margin: const EdgeInsetsDirectional.only(end: 10),
                decoration: BoxDecoration(
                  color: sel ? AppColors.primary : AppColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: sel ? AppColors.primary : AppColors.textTertiary,
                    width: 1.6,
                  ),
                ),
                child: sel
                    ? const Icon(Icons.check_rounded,
                        size: 16, color: Colors.white)
                    : null,
              ),
              Expanded(
                child: IgnorePointer(
                  child: Container(
                    foregroundDecoration: sel
                        ? BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.06),
                            borderRadius: AppRadius.card,
                            border: Border.all(
                                color: AppColors.primary, width: 1.6),
                          )
                        : null,
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!can) return child;
    Widget w = GestureDetector(
      onLongPress: () => _startSelection(id),
      child: child,
    );
    if (action.swipe) {
      w = Dismissible(
        key: ValueKey('swipe_$id'),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => _confirm(1),
        onDismissed: (_) => _run([item]),
        background: _SwipeBackground(label: action.label, icon: action.icon),
        child: w,
      );
    }
    return w;
  }
}

/// سطر صغير فوق القائمة: العدد + زر «تحديد».
class _CountRow extends StatelessWidget {
  const _CountRow({this.label, this.onSelect});
  final String? label;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          if (label != null)
            Expanded(
              child: Text(label!,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary)),
            )
          else
            const Spacer(),
          if (onSelect != null)
            TextButton.icon(
              onPressed: onSelect,
              icon: const Icon(Icons.checklist_rounded, size: 18),
              label: const Text('تحديد'),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}

/// شريط التحديد المتعدد: إغلاق، العدد، تحديد الكل، وزر الإجراء.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.allSelected,
    required this.busy,
    required this.label,
    required this.icon,
    required this.onClose,
    required this.onToggleAll,
    required this.onRun,
  });

  final int count;
  final bool allSelected;
  final bool busy;
  final String label;
  final IconData icon;
  final VoidCallback onClose;
  final VoidCallback onToggleAll;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: AppRadius.card,
        boxShadow: AppShadows.md,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'إلغاء التحديد',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
          Expanded(
            child: Text(
              count == 0 ? 'اختر العناصر' : '$count محدد',
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15),
            ),
          ),
          TextButton(
            onPressed: onToggleAll,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(allSelected ? 'إلغاء الكل' : 'تحديد الكل'),
          ),
          const SizedBox(width: 4),
          FilledButton.icon(
            onPressed: onRun,
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Icon(icon, size: 18),
            label: Text(label),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              disabledBackgroundColor: Colors.white.withValues(alpha: 0.18),
              disabledForegroundColor: Colors.white60,
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.control),
            ),
          ),
        ],
      ),
    );
  }
}

/// خلفية السحب الجانبي.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: AlignmentDirectional.centerEnd,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: const BoxDecoration(
        color: AppColors.danger,
        borderRadius: AppRadius.card,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// مؤشّر صغير أسفل القائمة أثناء جلب الدفعة التالية.
class _LoadingMore extends StatelessWidget {
  const _LoadingMore();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}
