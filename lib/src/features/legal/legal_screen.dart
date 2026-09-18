import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'legal_documents.dart';

/// شاشة عرض مستند قانوني (شروط الاستخدام / سياسة الخصوصية) بشكل مقروء ومرتّب.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});

  final LegalDoc doc;

  /// اختصارات جاهزة للفتح المباشر.
  static Widget terms() => const LegalScreen(doc: kTermsDoc);
  static Widget privacy() => const LegalScreen(doc: kPrivacyDoc);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: Text(doc.title,
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          Text(kLegalLastUpdated,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          Text(doc.intro,
              style: const TextStyle(
                  fontSize: 14, height: 1.9, color: AppColors.textPrimary)),
          const SizedBox(height: 20),
          for (final s in doc.sections) ...[
            Text(s.title,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy)),
            const SizedBox(height: 8),
            for (final p in s.paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(p,
                    style: const TextStyle(
                        fontSize: 14,
                        height: 1.9,
                        color: AppColors.textPrimary)),
              ),
            const SizedBox(height: 14),
          ],
          const Divider(),
          const SizedBox(height: 8),
          const Text(
            'هذه النصوص مبدئية ويُنصح بمراجعتها قانونياً قبل الاعتماد الرسمي.',
            style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }
}
