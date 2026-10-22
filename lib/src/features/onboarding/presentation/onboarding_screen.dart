import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../application/onboarding_providers.dart';
import '../domain/onboarding_page_data.dart';
import 'widgets/onboarding_image.dart';
import 'widgets/page_dots.dart';

/// ثلاث شاشات تعريف قصيرة: رسمة كبيرة، عنوان، سطر شرح، ثم زر واحد.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final PageController _controller = PageController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(onboardingSeenProvider.notifier).markSeen();
  }

  void _next() {
    final index = ref.read(onboardingIndexProvider);
    if (index == onboardingPages.length - 1) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(onboardingIndexProvider);
    final isLast = index == onboardingPages.length - 1;

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 420,
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: AppGradients.header),
            ),
          ),
          SafeArea(
            child: ResponsiveCenter(
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                        context.pagePadding, 8, context.pagePadding, 0),
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Image.asset(
                            'assets/images/logo.png',
                            width: 44,
                            height: 44,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.water_drop_rounded,
                              color: AppColors.primary,
                            ),
                          ),
                          const Spacer(),
                          // «تخطّي» يختفي في الصفحة الأخيرة: الزر الرئيسي يكفي.
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: isLast ? 0 : 1,
                            child: IgnorePointer(
                              ignoring: isLast,
                              child: TextButton(
                                onPressed: _finish,
                                child: const Text('تخطّي'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: onboardingPages.length,
                      onPageChanged: (value) =>
                          ref.read(onboardingIndexProvider.notifier).set(value),
                      itemBuilder: (context, i) =>
                          _OnboardingPage(data: onboardingPages[i]),
                    ),
                  ),
                  PageDots(count: onboardingPages.length, activeIndex: index),
                  const SizedBox(height: 22),
                  Padding(
                    padding:
                        EdgeInsets.symmetric(horizontal: context.pagePadding),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _next,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Row(
                            key: ValueKey(isLast),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(isLast ? 'ابدأ الآن' : 'التالي'),
                              const SizedBox(width: 8),
                              // يُعكس في RTL فيشير يساراً (للأمام).
                              const Icon(Icons.arrow_forward_rounded, size: 19),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.data});

  final OnboardingPageData data;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          OnboardingImage(asset: data.image),
          const SizedBox(height: 36),
          Text(
            data.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            data.description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15.5,
              color: AppColors.textSecondary,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
