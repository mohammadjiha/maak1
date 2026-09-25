import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/prefs/hidden_items.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/app_snack.dart';
import '../auth/application/auth_providers.dart';

/// نوع المحتوى المُبلَّغ عنه.
enum ReportType { review, chat, user }

final reportServiceProvider =
    Provider<ReportService>((ref) => ReportService(ref));

/// يكتب بلاغات المستخدمين إلى مجموعة reports ليراجعها المشرف
/// (متطلّب App Store لأي محتوى ينشئه المستخدمون).
class ReportService {
  ReportService(this.ref);
  final Ref ref;

  Future<void> submit({
    required ReportType type,
    required String targetId,
    String targetName = '',
    required String reason,
  }) async {
    if (!ref.read(firebaseReadyProvider)) return;
    final reporterId = ref.read(authRepositoryProvider).currentUserId;
    await FirebaseFirestore.instance.collection('reports').add({
      'type': type.name,
      'targetId': targetId,
      'targetName': targetName,
      'reason': reason,
      'reporterId': reporterId,
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

const _reasons = [
  'محتوى مسيء أو غير لائق',
  'مضايقة أو تنمّر',
  'محتوى مضلّل أو احتيال',
  'رسائل مزعجة (سبام)',
  'سبب آخر',
];

/// يعرض ورقة اختيار سبب البلاغ ثم يرسله. يعيد true عند الإرسال.
Future<bool> showReportSheet(
  BuildContext context,
  WidgetRef ref, {
  required ReportType type,
  required String targetId,
  String targetName = '',
}) async {
  final reason = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text('الإبلاغ عن محتوى',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy)),
            ),
          ),
          for (final r in _reasons)
            ListTile(
              title: Text(r, textAlign: TextAlign.right),
              onTap: () => Navigator.of(context).pop(r),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  if (reason == null) return false;
  await ref.read(reportServiceProvider).submit(
        type: type,
        targetId: targetId,
        targetName: targetName,
        reason: reason,
      );
  if (context.mounted) {
    showAppSnack(context, 'تم استلام بلاغك وسيُراجَع من الإدارة',
        type: SnackType.success);
  }
  return true;
}

/// مجموعة معرّفات المستخدمين المحظورين محلياً (تُخفى محتوياتهم).
final blockedUsersProvider = Provider<Set<String>>(
  (ref) => ref.watch(hiddenItemsProvider('blocked_users')),
);

/// مجموعة معرّفات المحطات المحظورة محلياً.
final blockedStationsProvider = Provider<Set<String>>(
  (ref) => ref.watch(hiddenItemsProvider('blocked_stations')),
);
