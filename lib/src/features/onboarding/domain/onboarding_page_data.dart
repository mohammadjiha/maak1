import 'package:flutter/foundation.dart';

@immutable
class OnboardingPageData {
  const OnboardingPageData({
    required this.image,
    required this.title,
    required this.description,
  });

  final String image;
  final String title;
  final String description;
}

const onboardingPages = <OnboardingPageData>[
  OnboardingPageData(
    image: 'assets/images/onboarding_3.png',
    title: 'اكتشف أقرب محطة مياه',
    description: 'شاهد المحطات المتاحة حولك وقارن الأسعار والتقييمات.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding_2.png',
    title: 'اطلب وتابع طلبك',
    description: 'اطلب الكمية المناسبة وتابع سيارة التوصيل لحظة بلحظة.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding_1.png',
    title: 'مياه موثوقة إلى باب منزلك',
    description: 'اختر المحطات الموثوقة وقيّم تجربتك بعد كل طلب.',
  ),
];
