import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../application/wallet_providers.dart';

/// نافذة إدخال مبلغ لإيداع/سحب من المحفظة.
Future<void> showWalletAmountSheet(
  BuildContext context, {
  required bool deposit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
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
    final notifier = ref.read(walletActionsProvider.notifier);
    final ok = widget.deposit
        ? await notifier.deposit(amount)
        : await notifier.withdraw(amount);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      _snack(widget.deposit ? 'تمت إضافة الرصيد' : 'تم السحب');
    } else {
      final error = ref.read(walletActionsProvider).error;
      _snack(error != null
          ? '$error'.replaceFirst('Exception: ', '')
          : 'تعذّرت العملية');
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(walletActionsProvider).isLoading;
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
          Text(widget.deposit ? 'إضافة رصيد' : 'سحب رصيد',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.navy)),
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
                fontSize: 26, fontWeight: FontWeight.bold, color: AppColors.navy),
            decoration: InputDecoration(
              hintText: '0.00',
              suffixText: 'د.أ',
              filled: true,
              fillColor: AppColors.background,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300)),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: busy ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    widget.deposit ? AppColors.navy : Colors.red.shade600,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(widget.deposit ? 'إضافة' : 'سحب',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
