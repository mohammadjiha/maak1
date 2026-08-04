import 'package:flutter/material.dart';

import '../../../../core/responsive/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/station.dart';

/// صورة واجهة المحطة مع اسمها وحالتها فوقها.
class StationHero extends StatelessWidget {
  const StationHero({super.key, required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 10,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (station.imageUrl.isEmpty)
            const _ImagePlaceholder()
          else
            Image.network(
              station.imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => const _ImagePlaceholder(),
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const _ImagePlaceholder(),
            ),
          // تدرّج يضمن قراءة النص فوق أي صورة يرفعها صاحب المحطة.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black87],
                stops: [0.45, 1],
              ),
            ),
          ),
          Positioned(
            right: context.pagePadding,
            left: context.pagePadding,
            bottom: context.scale(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (station.isVerified) const _VerifiedBadge(),
                SizedBox(height: context.scale(8)),
                Text(
                  station.name,
                  style: TextStyle(
                    fontSize: context.scale(22),
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.3,
                  ),
                ),
                SizedBox(height: context.scale(4)),
                Text(
                  '${station.region} — ${station.city}',
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ],
            ),
          ),
          Positioned(
            top: context.scale(12),
            right: context.pagePadding,
            child: _CircleButton(
              icon: station.isOpen ? Icons.check_circle : Icons.schedule,
              tooltip: station.isOpen ? 'متاحة الآن' : 'مغلقة الآن',
              color: station.isOpen ? Colors.green.shade600 : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cardSurface,
      alignment: Alignment.center,
      child: const Icon(
        Icons.water_drop_outlined,
        size: 56,
        color: AppColors.dotInactive,
      ),
    );
  }
}

class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'موثوقة',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.tooltip,
    required this.color,
  });

  final IconData icon;
  final String tooltip;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: CircleAvatar(
        radius: 18,
        backgroundColor: Colors.white,
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }
}
