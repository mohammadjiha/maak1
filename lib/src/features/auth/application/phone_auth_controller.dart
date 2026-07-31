import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_failure.dart';
import 'auth_providers.dart';

@immutable
class PhoneAuthState {
  const PhoneAuthState({this.phoneE164 = '', this.verificationId});

  final String phoneE164;
  final String? verificationId;

  bool get codeSent => verificationId != null;

  PhoneAuthState copyWith({String? phoneE164, String? verificationId}) {
    return PhoneAuthState(
      phoneE164: phoneE164 ?? this.phoneE164,
      verificationId: verificationId ?? this.verificationId,
    );
  }
}

final phoneAuthControllerProvider =
    AsyncNotifierProvider<PhoneAuthController, PhoneAuthState>(
  PhoneAuthController.new,
);

class PhoneAuthController extends AsyncNotifier<PhoneAuthState> {
  @override
  PhoneAuthState build() => const PhoneAuthState();

  PhoneAuthState get _current => state.value ?? const PhoneAuthState();

  /// يرسل رمز التحقق. يعيد true عند النجاح.
  Future<bool> sendOtp(String phoneE164) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final id = await ref.read(authRepositoryProvider).sendOtp(phoneE164);
      return PhoneAuthState(phoneE164: phoneE164, verificationId: id);
    });
    state = result;
    return !result.hasError;
  }

  /// يعيد إرسال الرمز لنفس الرقم.
  Future<bool> resendOtp() => sendOtp(_current.phoneE164);

  /// يتحقق من الرمز المُدخل. يعيد true عند نجاح تسجيل الدخول.
  Future<bool> verifyOtp(String code) async {
    final verificationId = _current.verificationId;
    if (verificationId == null) {
      state = AsyncValue.error(
        const AuthFailure('اطلب رمز التحقق أولاً.'),
        StackTrace.current,
      );
      return false;
    }

    final previous = _current;
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).verifyOtp(
            verificationId: verificationId,
            code: code,
          );
      return previous;
    });
    state = result;
    return !result.hasError;
  }

  /// يمسح رسالة الخطأ عند بدء المستخدم بالتعديل.
  void clearError() {
    if (state.hasError) state = AsyncValue.data(_current);
  }
}
