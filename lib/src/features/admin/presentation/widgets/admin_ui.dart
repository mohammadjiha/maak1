import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/app_dialogs.dart';
import '../../../../core/ui/app_errors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/ds.dart';
import '../../../../core/ui/paged_list.dart';
import '../../../../core/ui/skeletons.dart';
import '../../data/admin_repository.dart';

// ـــــــــ تنسيق ـــــــــ

String adminMoney(double v, {int digits = 1}) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(digits).split('.');
  final d = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < d.length; i++) {
    if (i > 0 && (d.length - i) % 3 == 0) b.write(',');
    b.write(d[i]);
  }
  final frac = parts.length > 1 && digits > 0 ? '.${parts[1]}' : '';
  return '${neg ? '-' : ''}$b$frac د.أ';
}

String adminDate(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  return '${l.year}/${l.month}/${l.day}';
}

String adminDateTime(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}/${l.month}/${l.day}  ${two(l.hour)}:${two(l.minute)}';
}

/// «منذ…» مختصرة لآخر نشاط.
String adminAgo(DateTime? d) {
  if (d == null) return '—';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
  if (diff.inDays == 1) return 'أمس';
  if (diff.inDays < 30) return 'منذ ${diff.inDays} يوم';
  return adminDate(d);
}

// ـــــــــ تنفيذ الإجراءات ـــــــــ

/// يشغّل إجراء مشرف (اختيارياً بعد تأكيد) ويعرض نتيجة واضحة.
Future<bool> runAdminAction(
  BuildContext context,
  Future<void> Function() action, {
  String success = 'تم الحفظ',
  String? confirmTitle,
  String? confirmMessage,
  String confirmLabel = 'تأكيد',
  bool destructive = false,
  IconData confirmIcon = Icons.help_outline_rounded,
}) async {
  if (confirmTitle != null) {
    final ok = await confirmAction(
      context,
      title: confirmTitle,
      message: confirmMessage ?? '',
      confirmLabel: confirmLabel,
      destructive: destructive,
      icon: confirmIcon,
    );
    if (!ok) return false;
  }
  try {
    await action();
    if (context.mounted) {
      showAppSnack(context, success, type: SnackType.success);
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'تعذّر التنفيذ: ${friendlyError(e)}',
          type: SnackType.error);
    }
    return false;
  }
}

/// رابط موقع على الخريطة (يفتح تطبيق الخرائط على الجوال أو المتصفح).
String mapLinkFor(double lat, double lng) =>
    'https://www.google.com/maps/search/?api=1&query=$lat,$lng';

Future<void> adminCall(String phone) async {
  if (phone.isEmpty) return;
  final uri = Uri(scheme: 'tel', path: phone);
  if (await canLaunchUrl(uri)) await launchUrl(uri);
}

Future<void> adminOpenUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null && await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// نافذة إدخال نص واحد (سبب، ملاحظة...). تعيد null عند الإلغاء.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String hint = '',
  String initial = '',
  String confirmLabel = 'حفظ',
  int maxLines = 3,
  bool required = true,
}) async {
  final c = TextEditingController(text: initial);
  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
      child: StatefulBuilder(
        builder: (ctx, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(
              controller: c,
              autofocus: true,
              minLines: 1,
              maxLines: maxLines,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: hint),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: required && c.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, c.text.trim()),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    ),
  );
  // نؤجّل التخلّص حتى تنتهي حركة إغلاق الورقة (الحقل ما زال مرسوماً).
  Future.delayed(const Duration(milliseconds: 500), c.dispose);
  return result;
}

// ـــــــــ مكوّنات ـــــــــ

/// بطاقة مؤشّر: أيقونة ملوّنة، رقم كبير، ووصف. قابلة للضغط اختيارياً.
class AdminKpi extends StatelessWidget {
  const AdminKpi({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color = AppColors.primary,
    this.onTap,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy)),
          ),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 12.5, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

/// شبكة مؤشّرات: عمودان على الجوال، أربعة على الشاشات العريضة.
class AdminKpiGrid extends StatelessWidget {
  const AdminKpiGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 3 : 2);
      return GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        // على الجوال (عمودان) نعطي البطاقة ارتفاعاً أكبر كي لا يضيق النص.
        childAspectRatio: cols == 2 ? 1.25 : 1.45,
        children: children,
      );
    });
  }
}

/// سطر قائمة موحّد: أيقونة/صورة، عنوان، وصف، وطرف (شارة/مبلغ).
class AdminListTile extends StatelessWidget {
  const AdminListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      // داخل PagedList المسافات تديرها القائمة.
      margin: PagedItemScope.inList(context) ? EdgeInsets.zero : margin,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary)),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: AppColors.textSecondary)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// دائرة بالحرف الأول (للعملاء والمحطات بلا صورة).
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.name, {super.key, this.size = 42, this.icon});
  final String name;
  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppGradients.avatar,
      ),
      alignment: Alignment.center,
      child: t.isEmpty || icon != null
          ? Icon(icon ?? Icons.person_rounded,
              color: Colors.white, size: size * 0.5)
          : Text(t.characters.first,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w700)),
    );
  }
}

/// مربّع أيقونة ملوّن خفيف.
class IconSquare extends StatelessWidget {
  const IconSquare(this.icon,
      {super.key, this.color = AppColors.primary, this.size = 42});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

/// سطر «اسم: قيمة» داخل بطاقة تفاصيل.
/// سبب منع توثيق محطة لم يؤكد صاحبها بريده (تفرضه قواعد Firestore أيضاً).
const ownerEmailPending =
    'لا يمكن توثيق المحطة قبل أن يؤكد صاحبها بريده من الرابط الذي وصله.';

class AdminInfoRow extends StatelessWidget {
  const AdminInfoRow(this.label, this.value,
      {super.key, this.ltr = false, this.onTap, this.valueColor});
  final String label;
  final String value;
  final bool ltr;
  final VoidCallback? onTap;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final v = value.trim().isEmpty ? '—' : value;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.textSecondary)),
            ),
            Expanded(
              child: Text(
                v,
                textAlign: TextAlign.end,
                textDirection: ltr ? TextDirection.ltr : null,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: onTap != null
                      ? AppColors.primary
                      : (valueColor ?? AppColors.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة قسم بعنوان داخلي (للتفاصيل).
class AdminPanel extends StatelessWidget {
  const AdminPanel({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// شرائح تصفية أفقية.
class AdminFilterChips<T> extends StatelessWidget {
  const AdminFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (value, label) in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: value == selected,
                onSelected: (_) => onSelected(value),
              ),
            ),
        ],
      ),
    );
  }
}

/// حقل بحث موحّد. [value] يعيد النص الحالي إن أُعيد بناء الحقل (مثلاً بعد
/// خروجه من الشاشة أثناء التمرير في قائمة طويلة).
class AdminSearchField extends StatefulWidget {
  const AdminSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.value = '',
  });
  final String hint;
  final ValueChanged<String> onChanged;
  final String value;

  @override
  State<AdminSearchField> createState() => _AdminSearchFieldState();
}

class _AdminSearchFieldState extends State<AdminSearchField> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = widget.hint;
    final onChanged = widget.onChanged;
    return TextField(
      controller: _controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

/// شريط نسبة أفقي بعنوان وقيمة.
class AdminBar extends StatelessWidget {
  const AdminBar({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    this.color = AppColors.primary,
  });

  final String label;
  final String value;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.textPrimary)),
              ),
              Text(value,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: fraction.isNaN ? 0 : fraction.clamp(0, 1),
              minHeight: 9,
              backgroundColor: AppColors.water50,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ),
    );
  }
}

/// أعمدة عمودية بسيطة (مبيعات/طلبات يومية) — الزمن من اليسار لليمين.
class AdminColumnsChart extends StatelessWidget {
  const AdminColumnsChart({
    super.key,
    required this.values,
    required this.labels,
    this.height = 140,
    this.color = AppColors.primary,
    this.showValues = false,
  });

  final List<double> values;
  final List<String> labels;
  final double height;
  final Color color;
  final bool showValues;

  @override
  Widget build(BuildContext context) {
    final max = values.isEmpty ? 1.0 : values.reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: height,
      child: Row(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (showValues && values[i] > 0)
                    Text(values[i].toStringAsFixed(0),
                        style: const TextStyle(
                            fontSize: 9, color: AppColors.textSecondary)),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    height: (height - 30) *
                        (max <= 0 ? 0.02 : (values[i] / max).clamp(0.02, 1.0)),
                    decoration: BoxDecoration(
                      color: values[i] == max && max > 0
                          ? color
                          : color.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(labels[i],
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 9, color: AppColors.textSecondary)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// حالة «لا يوجد» صغيرة داخل قسم.
class AdminEmptyLine extends StatelessWidget {
  const AdminEmptyLine(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
                color: AppColors.water50, shape: BoxShape.circle),
            child: Icon(icon, color: AppColors.primary, size: 28),
          ),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

/// زر «تحميل المزيد» للقوائم الطويلة.
class LoadMoreButton extends StatelessWidget {
  const LoadMoreButton({super.key, required this.remaining, required this.onTap});
  final int remaining;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (remaining <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.expand_more_rounded),
        label: Text('تحميل المزيد ($remaining متبقٍّ)'),
      ),
    );
  }
}

/// غلاف صفحات المشرف: عرض محدود على الشاشات العريضة + سحب للتحديث.
class AdminPage extends StatelessWidget {
  const AdminPage({
    super.key,
    required this.title,
    this.children = const [],
    this.body,
    this.actions = const [],
    this.floatingActionButton,
    this.bottom,
    this.onRefresh,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  /// جسم مخصّص بدل [children] — للقوائم الطويلة (PagedList) التي تدير
  /// تمريرها وتحميلها التدريجي بنفسها.
  final Widget? body;
  final List<Widget> actions;
  final Widget? floatingActionButton;
  final Widget? bottom;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    if (body != null) {
      return Scaffold(
        appBar: _appBar(),
        floatingActionButton: floatingActionButton == null
            ? null
            : AboveFloatingNav(child: floatingActionButton!),
        bottomNavigationBar: bottom,
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: body,
          ),
        ),
      );
    }
    // داخل اللوحة يمرّ المحتوى خلف شريط التنقّل العائم: نترك مسافته
    // (ومسافة الزر العائم إن وُجد) أسفل القائمة.
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        (bottom == null ? MediaQuery.paddingOf(context).bottom : 0) +
            (floatingActionButton == null ? 28 : 96),
      ),
      children: children,
    );
    return Scaffold(
      appBar: _appBar(),
      floatingActionButton: floatingActionButton == null
          ? null
          : AboveFloatingNav(child: floatingActionButton!),
      bottomNavigationBar: bottom,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: onRefresh == null
              ? list
              : RefreshIndicator(onRefresh: onRefresh!, child: list),
        ),
      ),
    );
  }

  PreferredSizeWidget _appBar() => AppBar(
        title: subtitle == null
            ? Text(title)
            : Column(
                children: [
                  Text(title),
                  Text(subtitle!,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary)),
                ],
              ),
        actions: [...actions, const SizedBox(width: 6)],
      );
}

/// شارة رقمية صغيرة (عدّاد في القائمة).
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key, this.color = AppColors.danger});
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: Text(count > 99 ? '99+' : '$count',
          style: const TextStyle(
              color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

/// شارة حالة بنغمة دلالية (إعادة تصدير مختصرة).
StatusBadge toneBadge(String label, BadgeTone tone, {IconData? icon}) =>
    StatusBadge(label: label, tone: tone, icon: icon);

/// حذف نهائي من لوحة المشرف (فردي بالسحب أو متعدد بالتحديد) بعد تأكيد واضح.
/// [one] اسم المفرد معرّفاً («الطلب»)، و[many] الجمع («طلبات»).
ListBulkAction<T> adminDeleteAction<T>(
  AdminRepository repo, {
  required String one,
  required String many,
  String Function(T item)? pathOf,
  Future<void> Function(List<T> items)? run,
  bool Function(T item)? canSelect,
  String? warning,
}) {
  assert(pathOf != null || run != null);
  return ListBulkAction<T>(
    canSelect: canSelect,
    confirmTitle: (n) =>
        n == 1 ? 'حذف $one نهائياً؟' : 'حذف $n $many نهائياً؟',
    confirmMessage: (_) => [
      'رح ينحذف من قاعدة البيانات عند الكل، وما في تراجع.',
      ?warning,
    ].join('\n'),
    confirmLabel: 'حذف نهائي',
    run: run ?? (items) => repo.deleteMany(items.map(pathOf!)),
    doneMessage: (n) =>
        n == 1 ? 'انحذف $one نهائياً' : 'انحذفت $n $many نهائياً',
  );
}

/// جسم قائمة مشرف موحّد: تحميل/خطأ/قائمة تُعرض 5 بـ5 مع تحديد وحذف.
Widget adminPagedBody<T>({
  required AsyncValue<Object?> async,
  required List<T> items,
  required String Function(T item) idOf,
  required Widget Function(BuildContext context, T item) itemBuilder,
  List<Widget> header = const [],
  Widget? empty,
  Object? resetKey,
  ListBulkAction<T>? action,
  VoidCallback? onRetry,
  Future<void> Function()? onRefresh,
  double bottomExtra = 28,
}) {
  if (async.isLoading && !async.hasValue) {
    return const SkeletonList(count: 4);
  }
  if (async.hasError && !async.hasValue) {
    return AppErrorView(error: async.error, onRetry: onRetry);
  }
  return PagedList<T>(
    items: items,
    idOf: idOf,
    itemBuilder: itemBuilder,
    header: header,
    empty: empty,
    resetKey: resetKey,
    action: action,
    onRefresh: onRefresh,
    spacing: 10,
    bottomExtra: bottomExtra,
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
  );
}
