import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/phone_auth_controller.dart';
import '../domain/auth_mode.dart';
import 'otp_screen.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/phone_field.dart';

/// ربط رقم بالحساب المفتوح بعد تأكيده برمز SMS: يدخل صاحبه بعدها بالرقم أو
/// بالبريد إلى الحساب نفسه، ولا يُنشأ له حساب ثانٍ.
class LinkPhoneScreen extends ConsumerStatefulWidget {
  const LinkPhoneScreen({super.key});

  @override
  ConsumerState<LinkPhoneScreen> createState() => _LinkPhoneScreenState();
}

class _LinkPhoneScreenState extends ConsumerState<LinkPhoneScreen> {
  final _phone = TextEditingController();
  Country _country = supportedCountries.first;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    // لا يبقى رقم أو رمز من محاولة دخول سابقة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(phoneAuthControllerProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final error = validatePhone(_country, _phone.text);
    setState(() => _validationError = error);
    if (error != null) return;
    FocusScope.of(context).unfocus();
    final sent = await ref
        .read(phoneAuthControllerProvider.notifier)
        .sendOtp(toE164(_country, _phone.text), mode: AuthMode.link);
    if (!mounted || !sent) return;
    // أندرويد قد يتحقق من الرقم فوراً: تمّ الربط، لا رمز لإدخاله.
    if (ref.read(phoneAuthControllerProvider).value?.verified ?? false) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const OtpScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(phoneAuthControllerProvider);
    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      hero: const AuthBadge(icon: Icons.smartphone_rounded),
      title: 'تأكيد رقم الهاتف',
      subtitle: 'بنرسلك رمز تحقق برسالة نصية، وبعدها تدخل بالرقم أو بالبريد '
          'إلى نفس الحساب.',
      children: [
        PhoneField(
          controller: _phone,
          country: _country,
          onCountryChanged: (c) => setState(() => _country = c),
          errorText: _validationError,
          onSubmitted: _submit,
        ),
        if (state.hasError) ...[
          const SizedBox(height: 12),
          AuthErrorBanner(message: '${state.error}'),
        ],
        const SizedBox(height: 22),
        LoadingButton(
          label: 'إرسال الرمز',
          loading: state.isLoading,
          onPressed: _submit,
        ),
      ],
    );
  }
}
