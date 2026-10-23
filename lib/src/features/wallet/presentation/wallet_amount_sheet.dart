import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/wallet_providers.dart';

/// نافذة إدخال مبلغ لإيداع/سحب من المحفظة.
Future<void> showWalletAmountSheet(
  BuildContext context, {
  required bool deposit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AmountSheet(deposit: deposit),
  );
}

class _AmountSheet extends ConsumerStatefulWidget {
  const _AmountSheet({required this.deposit});
  final bool deposit;

  @override
  ConsumerState<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends ConsumerState<_AmountSheet> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      _snack('أدخل مبلغاً صحيحاً');
      return;
    }
    // قواعد Firestore ترفض الطلب فوق ١٠٬٠٠٠ برسالة صلاحيات غامضة.
    if (amount > 10000) {
      _snack('الحد الأقصى للطلب الواحد 10,000 د.أ');
      return;
    }
    final notifier = ref.read(walletActionsProvider.notifier);
    final ok = widget.deposit
        ? await notifier.deposit(amount)
        : await notifier.withdraw(amount);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      final viaAdmin = notifier.needsApproval;
      _snack(
        viaAdmin
            ? (widget.deposit
                ? 'أُرسل طلب الإيداع للإدارة، ويُضاف الرصيد بعد التأكد من التحويل'
                : 'أُرسل طلب السحب للإدارة وسيُراجَع قريباً')
            : (widget.deposit ? 'تمت إضافة الرصيد' : 'تم السحب'),
        type: SnackType.success,
      );
    } else {
      final error = ref.read(walletActionsProvider).error;
      _snack(
        error != null
            ? '$error'.replaceFirst('Exception: ', '')
            : 'تعذّرت العملية',
        type: SnackType.error,
      );
    }
  }

  void _snack(String m, {SnackType type = SnackType.info}) =>
      showAppSnack(context, m, type: type);

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(walletActionsProvider).isLoading;
    // في الوضع الحقيقي تمرّ العملية بمراجعة الإدارة؛ النصوص تعكس ذلك.
    final viaAdmin = ref.read(walletActionsProvider.notifier).needsApproval;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.deposit ? 'إضافة رصيد' : 'سحب رصيد',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: AppColors.textPrimary)),
          const SizedBox(height: 4),
          if (viaAdmin)
          Text(
            widget.deposit
                ? 'بعد التحويل يراجع فريق غيث الطلب ويُضاف الرصيد.'
                : 'يُراجَع طلب السحب ويُحوَّل المبلغ لحسابك.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            textAlign: TextAlign.center,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
            ],
            style: const TextStyle(
                fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.navy),
            decoration: const InputDecoration(
              hintText: '0.00',
              suffixText: 'د.أ',
              fillColor: AppColors.water50,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            ),
          ),
          const SizedBox(height: 10),
          // مبالغ سريعة شائعة.
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              for (final v in const [5, 10, 20, 50])
                ActionChip(
                  label: Text('$v د.أ'),
                  onPressed: () => setState(() => _amount.text = '$v'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: busy ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  widget.deposit ? AppColors.primary : AppColors.navy,
              disabledBackgroundColor:
                  widget.deposit ? AppColors.primary : AppColors.navy,
            ),
            child: busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.4, color: Colors.white))
                : Text(viaAdmin
                    ? (widget.deposit ? 'إرسال طلب الإيداع' : 'إرسال طلب السحب')
                    : (widget.deposit ? 'إضافة' : 'سحب')),
          ),
        ],
      ),
    );
  }
}
