import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/order.dart';

/// يطلب من صاحب المحطة سبب الإلغاء (يظهر للعميل). يعيد السبب أو null إن تراجع.
Future<String?> showCancelReasonSheet(
  BuildContext context, {
  String title = 'سبب إلغاء الطلب',
  String confirmLabel = 'إلغاء الطلب',
  String subtitle = 'يظهر السبب للعميل مع إشعار الإلغاء.',
  List<String> reasons = kStationCancelReasons,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CancelReasonSheet(
        title: title,
        confirmLabel: confirmLabel,
        subtitle: subtitle,
        reasons: reasons),
  );
}

class _CancelReasonSheet extends StatefulWidget {
  const _CancelReasonSheet({
    required this.title,
    required this.confirmLabel,
    required this.subtitle,
    required this.reasons,
  });

  final String title;
  final String confirmLabel;
  final String subtitle;

  /// آخرها «سبب آخر» يفتح حقل نص.
  final List<String> reasons;

  @override
  State<_CancelReasonSheet> createState() => _CancelReasonSheetState();
}

class _CancelReasonSheetState extends State<_CancelReasonSheet> {
  String? _selected;
  final _other = TextEditingController();

  bool get _isOther => _selected == widget.reasons.last;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  String? get _reason {
    if (_selected == null) return null;
    if (_isOther) {
      final t = _other.text.trim();
      return t.isEmpty ? null : t;
    }
    return _selected;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text(widget.subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            RadioGroup<String>(
              groupValue: _selected,
              onChanged: (v) => setState(() => _selected = v),
              child: Column(
                children: [
                  for (final r in widget.reasons)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        color: _selected == r
                            ? AppColors.water50
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _selected == r
                              ? AppColors.primary
                              : Colors.transparent,
                          width: 1.4,
                        ),
                      ),
                      child: RadioListTile<String>(
                        value: r,
                        title: Text(r, style: const TextStyle(fontSize: 14)),
                        dense: true,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                ],
              ),
            ),
            if (_isOther)
              TextField(
                controller: _other,
                autofocus: true,
                maxLength: 120,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'اكتب السبب باختصار',
                ),
              ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _reason == null
                  ? null
                  : () => Navigator.of(context).pop(_reason),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                minimumSize: const Size.fromHeight(52),
              ),
              child: Text(widget.confirmLabel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('تراجع'),
            ),
          ],
        ),
      ),
    );
  }
}
