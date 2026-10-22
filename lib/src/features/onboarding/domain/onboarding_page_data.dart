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
    image: 'assets/images/onboarding_3_clean.png',
    title: 'اكتشف أقرب محطة مياه',
    description: 'شوف المحطات حولك وقارن الأسعار والتقييمات قبل ما تطلب.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding_2_clean.png',
    title: 'اطلب وتابع طلبك',
    description: 'اختر الكمية وتابع سيارة التوصيل على الخريطة لحظة بلحظة.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding_1_clean.png',
    title: 'مياه موثوقة لباب بيتك',
    description: 'محطات موثّقة، وتقدر تقيّم تجربتك بعد كل طلب.',
  ),
];
