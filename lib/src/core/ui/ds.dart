import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// مكوّنات نظام تصميم غيث المشتركة — تُستخدم بكل شاشات العميل كي يبقى
/// الشكل واحداً: بطاقة، شارة حالة، عنوان قسم، زر أيقونة، صورة مائية بديلة،
/// موجة ماء، تبويبات مقسّمة.

// ـــــــــ شريط التنقّل العائم ـــــــــ
//
// الهياكل الثلاثة (العميل، صاحب المحطة، المشرف) تستخدم Scaffold.extendBody
// فيمرّ المحتوى خلف الشريط ويبقى ما حوله شفافاً. Scaffold يُبلغ ارتفاع الشريط
// عبر MediaQuery.padding.bottom، لذا تُضاف هذه المسافة أسفل القوائم.

/// ارتفاع ما يغطّيه شريط التنقّل العائم من أسفل الصفحة (صفر خارج الهياكل).
double floatingNavInset(BuildContext context) {
  final mq = MediaQuery.of(context);
  final inset = mq.padding.bottom - mq.viewPadding.bottom;
  return inset > 0 ? inset : 0;
}

/// حشوة أسفل القوائم: [extra] فوق شريط التنقّل العائم أو حافة النظام.
double listBottomPadding(BuildContext context, [double extra = 24]) =>
    MediaQuery.paddingOf(context).bottom + extra;

/// يرفع الزر العائم (FAB) فوق شريط التنقّل العائم داخل الهياكل.
class AboveFloatingNav extends StatelessWidget {
  const AboveFloatingNav({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // الـ Scaffold الداخلي يُصفّر الحشوة السفلية في سياق الزر العائم، فيُقرأ
    // ارتفاع الشريط من سياق الـ Scaffold نفسه (تحت جسم الهيكل) وإلا غطّاه.
    final scaffold = Scaffold.maybeOf(context);
    return Padding(
      padding: EdgeInsets.only(
          bottom: floatingNavInset(scaffold?.context ?? context)),
      child: child,
    );
  }
}

/// تبويب في [FloatingNavBar].
class FloatingNavItem {
  const FloatingNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge = 0,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;

  /// عدد يظهر كشارة حمراء على الأيقونة (0 = بلا شارة).
  final int badge;
}

/// شريط التنقّل السفلي العائم (نفسه للعميل وصاحب المحطة والمشرف): بطاقة
/// بيضاء بزوايا دائرية وما حولها شفاف. التبويب المختار كبسولة زرقاء فيها
/// الأيقونة والاسم، والبقية أيقونات فقط. يُستخدم مع `Scaffold(extendBody: true)`.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<FloatingNavItem> items;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: AppShadows.lg,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < items.length; i++)
              i == selectedIndex
                  ? Flexible(
                      child: _NavPill(item: items[i], onTap: () => onSelected(i)),
                    )
                  : _NavIcon(item: items[i], onTap: () => onSelected(i)),
          ],
        ),
      ),
    );
  }
}

/// أيقونة مع شارة عدد اختيارية.
class _BadgedIcon extends StatelessWidget {
  const _BadgedIcon({required this.icon, required this.badge, required this.color});
  final IconData icon;
  final int badge;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: badge > 0,
      label: Text(badge > 99 ? '99+' : '$badge'),
      backgroundColor: AppColors.danger,
      offset: const Offset(6, -6),
      child: Icon(icon, size: 24, color: color),
    );
  }
}

/// التبويب المختار: كبسولة زرقاء بالأيقونة والاسم.
class _NavPill extends StatelessWidget {
  const _NavPill({required this.item, required this.onTap});
  final FloatingNavItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: true,
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        // ظهور ناعم عند الانتقال للتبويب.
        tween: Tween(begin: 0.85, end: 1),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        builder: (context, t, child) => Transform.scale(scale: t, child: child),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: AppColors.primary,
            shape: const StadiumBorder(),
            shadows: AppShadows.primaryGlow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: SizedBox(
                height: 46,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _BadgedIcon(
                        icon: item.activeIcon,
                        badge: item.badge,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// تبويب غير مختار: أيقونة فقط (مع الاسم للقارئ الصوتي وعند الضغط المطوّل).
class _NavIcon extends StatelessWidget {
  const _NavIcon({required this.item, required this.onTap});
  final FloatingNavItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.label,
      child: Semantics(
        selected: false,
        button: true,
        label: item.label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: _BadgedIcon(
                icon: item.icon,
                badge: item.badge,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// بطاقة بيضاء بزوايا 18 وظل أزرق خفيف (بدون حدود).
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.color = AppColors.surface,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color color;

  /// حدّ اختياري (مثلاً لإبراز عنصر محدّد).
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadius.card,
        boxShadow: AppShadows.md,
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.card,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// نغمة الشارة: دلالة اللون (حالة)، لا زينة.
enum BadgeTone { water, success, warning, danger, neutral, deep }

/// شارة حالة صغيرة بخلفية فاتحة ونص من نفس عائلة اللون.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = BadgeTone.water,
    this.icon,
    this.dot = false,
  });

  final String label;
  final BadgeTone tone;
  final IconData? icon;

  /// نقطة صغيرة قبل النص (مثل «● مفتوحة»).
  final bool dot;

  (Color bg, Color fg) get _colors => switch (tone) {
        BadgeTone.water => (AppColors.water50, AppColors.primaryDark),
        BadgeTone.success => (AppColors.successSoft, AppColors.successInk),
        BadgeTone.warning => (AppColors.warningSoft, AppColors.warningInk),
        BadgeTone.danger => (AppColors.dangerSoft, AppColors.dangerInk),
        BadgeTone.neutral => (AppColors.muted, AppColors.textSecondary),
        BadgeTone.deep => (AppColors.navy, Colors.white),
      };

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// عنوان قسم مع رابط اختياري («عرض الكل»).
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.only(top: 18, bottom: 10),
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          // بلا onAction يصبح النص معلومة (عدد مثلاً) بلون ثانوي لا رابطاً.
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      onAction == null ? FontWeight.w500 : FontWeight.w600,
                  color: onAction == null
                      ? AppColors.textSecondary
                      : AppColors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// زر أيقونة مربّع ناعم (40×40) أبيض بظل خفيف، مع نقطة تنبيه اختيارية.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.showDot = false,
    this.background = AppColors.surface,
    this.color = AppColors.textPrimary,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool showDot;
  final Color background;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppShadows.sm,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 21, color: color),
              if (showDot)
                Positioned(
                  top: 8,
                  left: 9,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// صورة بديلة «مائية» (تدرّج سماوي + قطرة) حين لا توجد صورة، أو صورة شبكية
/// بنفس الإطار.
class WaterThumb extends StatelessWidget {
  const WaterThumb({
    super.key,
    this.imageUrl = '',
    this.size = 78,
    this.radius = 14,
    this.icon = Icons.water_drop_rounded,
  });

  final String imageUrl;
  final double size;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppGradients.water,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white, size: size * 0.42),
    );
    if (imageUrl.isEmpty) return placeholder;
    // نفكّ ترميز الصورة بحجم عرضها فقط (لا بدقّتها الأصلية): ذاكرة أقل
    // وتمرير أنعم في القوائم الطويلة.
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        imageUrl,
        width: size,
        height: size,
        cacheWidth: px,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        // أثناء التحميل يظهر البديل المائي بدل مربع فارغ.
        frameBuilder: (_, child, frame, sync) =>
            sync || frame != null ? child : placeholder,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

/// موجة ماء ناعمة بطبقتين — تُوضع أسفل الرؤوس الملوّنة لتذوب في الصفحة.
class WaterWave extends StatelessWidget {
  const WaterWave({
    super.key,
    this.height = 56,
    this.color = AppColors.background,
  });

  final double height;

  /// لون الطبقة الأمامية (عادة لون خلفية الصفحة).
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _WavePainter(color)),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final back = Path()
      ..moveTo(0, h * 0.45)
      ..cubicTo(w * 0.18, h * 0.05, w * 0.33, h * 0.9, w * 0.5, h * 0.45)
      ..cubicTo(w * 0.68, h * 0.0, w * 0.85, h * 0.4, w, h * 0.35)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(back, Paint()..color = Colors.white.withValues(alpha: 0.28));

    final front = Path()
      ..moveTo(0, h * 0.68)
      ..cubicTo(w * 0.2, h * 0.35, w * 0.38, h * 1.0, w * 0.56, h * 0.66)
      ..cubicTo(w * 0.74, h * 0.35, w * 0.88, h * 0.62, w, h * 0.58)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(front, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.color != color;
}

/// تبويبات مقسّمة (Segmented) بخلفية سماوية وتبويب نشط أبيض.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: AppRadius.control,
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: i == index ? AppColors.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index ? AppShadows.sm : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                      color: i == index
                          ? AppColors.navy
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// شارة التقييم: نجمة ذهبية + الرقم + العدد.
class RatingPill extends StatelessWidget {
  const RatingPill({super.key, required this.value, this.count = 0});

  final double value;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, size: 16, color: AppColors.star),
        const SizedBox(width: 2),
        Text(
          value.toStringAsFixed(1),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        if (count > 0) ...[
          const SizedBox(width: 3),
          Text(
            '($count)',
            style: const TextStyle(
                fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}
