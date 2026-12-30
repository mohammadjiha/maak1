import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/driver_providers.dart';

/// الانضمام مندوب توصيل لمحطة برمز دعوة من صاحبها.
class JoinAsDriverScreen extends ConsumerStatefulWidget {
  const JoinAsDriverScreen({super.key});

  @override
  ConsumerState<JoinAsDriverScreen> createState() => _JoinAsDriverScreenState();
}

class _JoinAsDriverScreenState extends ConsumerState<JoinAsDriverScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final ok =
        await ref.read(driverActionsProvider.notifier).join(_code.text);
    if (!mounted) return;
    if (ok) {
      showAppSnack(context, 'انضممت مندوباً للمحطة', type: SnackType.success);
      Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      final error = ref.read(driverActionsProvider).error;
      showAppSnack(context, '${error ?? 'تعذّر الانضمام'}',
          type: SnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(driverActionsProvider).isLoading;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('الانضمام كمندوب توصيل')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'اطلب من صاحب المحطة رمز دعوة من «المندوبون» في تطبيقه، ثم اكتبه '
            'هنا. ستظهر لك الطلبات التي يسندها إليك فقط، ويُشارك موقعك مع '
            'العميل أثناء توصيل طلبه فقط.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            maxLength: 12,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
            ],
            style: const TextStyle(fontSize: 22, letterSpacing: 4),
            decoration: const InputDecoration(
              hintText: 'رمز الدعوة',
              counterText: '',
            ),
            onSubmitted: (_) => busy ? null : _join(),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: busy ? null : _join,
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('انضمام'),
            ),
          ),
        ],
      ),
    );
  }
}
