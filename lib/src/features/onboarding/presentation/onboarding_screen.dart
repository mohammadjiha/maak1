import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../application/onboarding_providers.dart';
import '../domain/onboarding_page_data.dart';
import 'widgets/onboarding_image.dart';
import 'widgets/page_dots.dart';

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
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(onboardingIndexProvider);
    final isLast = index == onboardingPages.length - 1;

    return Scaffold(
      body: SafeArea(
        child: ResponsiveCenter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: Column(
              children: [
                _TopBar(onSkip: _finish),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: onboardingPages.length,
                    onPageChanged: (value) =>
                        ref.read(onboardingIndexProvider.notifier).set(value),
                    itemBuilder: (context, i) => _OnboardingPage(
                      data: onboardingPages[i],
                    ),
                  ),
                ),
                PageDots(count: onboardingPages.length, activeIndex: index),
                SizedBox(height: context.scale(24)),
                ElevatedButton(
                  onPressed: _next,
                  style: isLast
                      ? ElevatedButton.styleFrom(
                          backgroundColor: AppColors.navy,
                          foregroundColor: Colors.white,
                        )
                      : null,
                  child: Text(isLast ? 'ابدأ الآن' : 'التالي'),
                ),
                SizedBox(height: context.scale(16)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onSkip});

  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(onPressed: onSkip, child: const Text('تخطّي')),
          IconButton(
            onPressed: onSkip,
            icon: const Icon(Icons.arrow_forward, color: AppColors.textPrimary),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: context.scale(8)),
          OnboardingImage(asset: data.image),
          SizedBox(height: context.scale(32)),
          Text(
            data.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: context.scale(24),
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
          SizedBox(height: context.scale(12)),
          Text(
            data.description,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: context.scale(15),
              color: AppColors.textSecondary,
              height: 1.7,
            ),
          ),
          SizedBox(height: context.scale(24)),
        ],
      ),
    );
  }
}
