import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/review_providers.dart';

/// يفتح نافذة تقييم المحطة. [orderId] يربط التقييم بطلب بعينه (من بطاقة
/// الطلب)؛ بدونه يُربط بأحدث طلب موصَّل لم يُقيَّم.
Future<void> showRateStationSheet(
  BuildContext context, {
  required String stationId,
  required String stationName,
  String? orderId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RateStationSheet(
        stationId: stationId, stationName: stationName, orderId: orderId),
  );
}

class _RateStationSheet extends ConsumerStatefulWidget {
  const _RateStationSheet(
      {required this.stationId, required this.stationName, this.orderId});
  final String stationId;
  final String stationName;
  final String? orderId;

  @override
  ConsumerState<_RateStationSheet> createState() => _RateStationSheetState();
}

class _RateStationSheetState extends ConsumerState<_RateStationSheet> {
  int _rating = 5;
  final _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(submitReviewProvider).isLoading;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('قيّم محطة ${widget.stationName}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.navy)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _rating = i),
                  icon: Icon(
                    i <= _rating ? Icons.star : Icons.star_border,
                    color: AppColors.star,
                    size: 36,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            inputFormatters: [LengthLimitingTextInputFormatter(1000)],
            textAlign: TextAlign.right,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'اكتب رأيك في الخدمة والتوصيل... (اختياري)',
              filled: true,
              fillColor: AppColors.background,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.border)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.border)),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: busy ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('إرسال التقييم',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final ok = await ref.read(submitReviewProvider.notifier).submit(
          stationId: widget.stationId,
          rating: _rating.toDouble(),
          comment: _comment.text,
          orderId: widget.orderId,
        );
    if (!mounted) return;
    Navigator.of(context).pop();
    if (ok) {
      showAppSnack(context, 'شكراً لتقييمك!', type: SnackType.success);
      return;
    }
    final err = '${ref.read(submitReviewProvider).error}';
    // رفض القاعدة لتقييم ثانٍ لنفس الطلب يصل كـ permission-denied.
    final duplicate =
        err.contains('مسبقاً') || err.contains('permission-denied');
    showAppSnack(
      context,
      duplicate
          ? 'قيّمت هذا الطلب مسبقاً — لكل طلب تقييم واحد.'
          : 'تعذّر إرسال التقييم، حاول مرة أخرى.',
      type: SnackType.error,
    );
  }
}
