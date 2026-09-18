import 'package:flutter/material.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _WaveBackground()),
          // الشعار والشعار النصي في منتصف الشاشة تماماً.
          SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Logo(),
                  SizedBox(height: context.scale(4)),
                  Text(
                    'مياهك أقرب مما تتخيّل',
                    style: TextStyle(
                      fontSize: context.scale(15),
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // مؤشّر التحميل ثابت أسفل الشاشة دون التأثير على مركزة الشعار.
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: context.scale(48)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: AppColors.primary,
                      ),
                    ),
                    SizedBox(height: context.scale(12)),
                    Text(
                      'جاري التحميل',
                      style: TextStyle(
                        fontSize: context.scale(13),
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // اللوجو يتضمّن اسم التطبيق، فلا حاجة لنص منفصل تحته.
    final size = context.scale(200);
    return Image.asset(
      'assets/images/logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stack) => Icon(
        Icons.water_drop,
        size: size,
        color: AppColors.primary,
      ),
    );
  }
}

/// أقواس مائية خفيفة في الخلفية كما في التصميم.
class _WaveBackground extends StatelessWidget {
  const _WaveBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _WavePainter());
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final center = Offset(size.width / 2, size.height * 0.42);
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(center, size.width * 0.28 * i, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
