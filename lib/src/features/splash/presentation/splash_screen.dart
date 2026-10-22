import 'package:flutter/material.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/ds.dart';

/// شاشة الإقلاع: خلفية مائية هادئة، الشعار في المنتصف بظهور ناعم،
/// وموجة في الأسفل تحمل مؤشّر التحميل.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final logo = context.scale(190);

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF5F9FC), Color(0xFFE3F1FC)],
          ),
        ),
        child: Stack(
          children: [
            // الشعار والسطر التعريفي في منتصف الشاشة تماماً.
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => Opacity(
                  opacity: v,
                  child: Transform.scale(scale: 0.92 + 0.08 * v, child: child),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      width: logo,
                      height: logo,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.water_drop_rounded,
                        size: logo * 0.6,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'مياهك أقرب مما تتخيّل',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // موجتان في الأسفل + مؤشّر التحميل فوقهما.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  // يغمق نحو الأسفل كي يبقى النص الأبيض مقروءاً.
                  Container(
                    height: 150,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF4BA3E3), AppColors.primaryDark],
                      ),
                    ),
                  ),
                  const Positioned(
                    top: -1,
                    left: 0,
                    right: 0,
                    child: RotatedBox(
                      quarterTurns: 2,
                      child: WaterWave(height: 70, color: Color(0xFFE3F1FC)),
                    ),
                  ),
                  const SafeArea(
                    top: false,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 10),
                          Text(
                            'جاري التحميل',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
