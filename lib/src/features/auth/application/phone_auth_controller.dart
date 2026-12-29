import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/application/profile_providers.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_mode.dart';
import 'auth_providers.dart';

@immutable
class PhoneAuthState {
  const PhoneAuthState({
    this.phoneE164 = '',
    this.verificationId,
    this.resendToken,
    this.mode = AuthMode.signIn,
    this.verified = false,
  });

  final String phoneE164;
  final String? verificationId;
  final int? resendToken;

  /// نيّة المستخدم عند بدء التحقق، نتحقق من مطابقتها للنتيجة.
  final AuthMode mode;

  /// اكتمل التحقق ومطابق للنيّة — الإشارة الوحيدة لإغلاق شاشة الرمز.
  final bool verified;

  bool get codeSent => verificationId != null;

  PhoneAuthState copyWith({bool? verified}) => PhoneAuthState(
        phoneE164: phoneE164,
        verificationId: verificationId,
        resendToken: resendToken,
        mode: mode,
        verified: verified ?? this.verified,
      );
}

final phoneAuthControllerProvider =
    AsyncNotifierProvider<PhoneAuthController, PhoneAuthState>(
  PhoneAuthController.new,
);

class PhoneAuthController extends AsyncNotifier<PhoneAuthState> {
  @override
  PhoneAuthState build() => const PhoneAuthState();

  PhoneAuthState get _current => state.value ?? const PhoneAuthState();

  /// رقم المحاولة الحالية: كل إرسال جديد (رقم آخر أو إعادة إرسال) يُبطل
  /// نتائج المحاولات السابقة التي قد تصل متأخرة (تحقق أندرويد التلقائي).
  int _attempt = 0;

  /// يرسل رمز التحقق. يعيد true عند النجاح.
  Future<bool> sendOtp(
    String phoneE164, {
    required AuthMode mode,
    int? resendToken,
  }) async {
    // ضغطة ثانية أثناء الإرسال لا تطلب رسالة ثانية.
    if (state.isLoading) return false;
    final attempt = ++_attempt;
    state = const AsyncValue.loading();
    var autoVerified = false;
    final result = await AsyncValue.guard(() async {
      // نفحص الرقم قبل الإرسال حتى لا نستهلك رسالة في محاولة مرفوضة.
      await _guardBeforeSending(phoneE164, mode);

      final repo = ref.read(authRepositoryProvider);
      final send = mode == AuthMode.link ? repo.sendLinkOtp : repo.sendOtp;
      final session = await send(
            phoneE164,
            resendToken: resendToken,
            isCurrent: () => attempt == _attempt,
            // التحقق التلقائي على أندرويد يمرّ بنفس فحص النيّة.
            onAutoVerified: (isNewUser) {
              autoVerified = true;
              return _completeAutoVerification(phoneE164, mode, isNewUser);
            },
          );
      return PhoneAuthState(
        phoneE164: phoneE164,
        verificationId: session.verificationId,
        resendToken: session.resendToken,
        mode: mode,
      );
    });
    // التحقق التلقائي حسم النتيجة بنفسه (نجاحاً أو رفضاً)؛ لا نعيدها لـ«أُرسل الرمز».
    if (autoVerified) return !state.hasError;
    // بدأت محاولة أحدث أثناء الانتظار: نتيجتها هي المعتمدة.
    if (attempt != _attempt) return false;
    state = result.hasError && mode == AuthMode.link
        ? AsyncValue.error(_linkError(result.error!), result.stackTrace!)
        : result;
    return !result.hasError;
  }

  /// رسائل تعطّل SMS تقترح البريد بديلاً؛ عند ربط الرقم المستخدم داخل
  /// حساب البريد أصلاً، فلا معنى لها.
  Object _linkError(Object error) =>
      error is AuthFailure && error.message.contains('البريد') &&
              !error.isLinkedToAnotherAccount
          ? AuthFailure(
              'إرسال الرسائل غير متاح حالياً، حاول لاحقاً أو تواصل مع الدعم.',
              error.code,
            )
          : error;

  /// يبدأ محاولة جديدة من الصفر (اختيار نوع حساب، خروج): لا يبقى رقم أو
  /// رمز أو خطأ محاولة سابقة، ولا يُقبل تحقق متأخر منها.
  void reset() {
    _attempt++;
    state = const AsyncValue.data(PhoneAuthState());
  }

  /// أندرويد التقط الرمز أو تحقق من الرقم فوراً وسجّل الدخول. نطبّق نفس
  /// فحص النيّة وفهرسة الرقم كالإدخال اليدوي، ثم نعلن الاكتمال لتُغلق
  /// شاشات المصادقة — وإلا بقي المستخدم عالقاً على شاشة الرمز وهو مسجّل.
  Future<void> _completeAutoVerification(
    String phoneE164,
    AuthMode mode,
    bool isNewUser,
  ) async {
    final base = PhoneAuthState(
      phoneE164: phoneE164,
      verificationId: _current.verificationId,
      resendToken: _current.resendToken,
      mode: mode,
    );
    try {
      await _confirmIntent(mode, isNewUser: isNewUser, phoneE164: phoneE164);
      state = AsyncValue.data(base.copyWith(verified: true));
    } catch (error, stack) {
      state = AsyncValue.error(error, stack);
    }
  }

  /// يعيد إرسال الرمز لنفس الرقم مستخدماً رمز إعادة الإرسال من Firebase.
  Future<bool> resendOtp() => sendOtp(
        _current.phoneE164,
        mode: _current.mode,
        resendToken: _current.resendToken,
      );

  /// يمنع إرسال رمز لا فائدة منه: رقم مسجّل عند إنشاء حساب. فشل الفحص
  /// نفسه لا يوقف العملية لأن التحقق النهائي يتم بعد إدخال الرمز.
  ///
  /// الدخول/الاستعادة ([AuthMode.signIn]) لا يُرفض هنا: الحسابات الأقدم من
  /// فهرس الأرقام ليست فيه، فرفضها قبل الإرسال يقفل أصحابها خارج حساباتهم.
  /// الحكم بعد الرمز ([_confirmIntent]) من Firebase نفسه: الرقم الجديد يُحذف
  /// حسابه فوراً ولا يصير حساب عميل أو صاحب محطة.
  Future<void> _guardBeforeSending(String phoneE164, AuthMode mode) async {
    // الوضع التلقائي يقبل الرقم المسجّل والجديد معاً.
    if (mode != AuthMode.signUp) return;
    final bool registered;
    try {
      registered =
          await ref.read(phoneIndexRepositoryProvider).isRegistered(phoneE164);
    } catch (_) {
      return;
    }

    if (mode == AuthMode.signUp && registered) {
      throw const AuthFailure(
        'هذا الرقم مسجّل مسبقاً. اختر "تسجيل الدخول" بدل إنشاء حساب.',
      );
    }
  }

  /// يتحقق من مطابقة نتيجة Firebase لنيّة المستخدم ويتراجع عند عدم التطابق.
  Future<void> _confirmIntent(
    AuthMode mode, {
    bool? isNewUser,
    String? phoneE164,
  }) async {
    final auth = ref.read(authRepositoryProvider);
    final isNew = isNewUser ?? false;

    // الرقم صار على الحساب المفتوح. نجدّد الجلسة ليظهر الرقم في رمزها (شرط
    // الفهرسة في القواعد)، ونكمل رقم التواصل إن كان فارغاً في ملفه.
    if (mode == AuthMode.link) {
      try {
        await auth.refreshSession();
        final id = auth.currentUserId;
        final linked = auth.currentUserPhone ?? '';
        if (id != null && linked.isNotEmpty) {
          await ref.read(profileRepositoryProvider).fillMissingPhone(id, linked);
        }
      } catch (_) {
        // الربط تمّ على الخادم؛ هذه إضافات لا تُفشله.
      }
    }

    // في الوضع التلقائي: الحساب القائم يدخل مباشرة، والجديد يكمل بياناته
    // (شاشة «أكمل بياناتك» تظهر تلقائياً لغياب الملف الشخصي).
    if (mode == AuthMode.signUp && !isNew) {
      await auth.signOut();
      throw const AuthFailure(
        'هذا الرقم مسجّل مسبقاً. اختر "تسجيل الدخول" بدل إنشاء حساب.',
      );
    }

    if (mode == AuthMode.signIn && isNew) {
      // نحذف الحساب الذي أنشأه Firebase تلقائياً حتى لا يبقى بلا بيانات.
      // إن تعذّر الحذف (انقطاع مثلاً) نخرج على الأقل: لا يبقى داخل التطبيق
      // بهوية لم يطلب إنشاءها، ولا صلاحيات لها بلا ملف.
      try {
        await auth.deleteCurrentUser();
      } catch (_) {
        await auth.signOut();
      }
      throw const AuthFailure(
        'لا يوجد حساب بهذا الرقم. اختر "إنشاء حساب" أولاً.',
      );
    }

    // نُسجّل الرقم فور نجاح التحقق لا عند إكمال البيانات، وإلا بقي من يترك
    // التسجيل في منتصفه قادراً على "إنشاء حساب" بنفس الرقم مرة أخرى.
    // القواعد تسمح بالإنشاء لا بالتعديل: الحساب القائم يُفهرس فقط إن لم
    // يكن في الفهرس (حسابات أقدم منه)، فيعمل فحص «إنشاء حساب» على رقمه.
    final uid = auth.currentUserId;
    final phone = auth.currentUserPhone ?? phoneE164 ?? _current.phoneE164;
    if (uid != null && phone.isNotEmpty) {
      final index = ref.read(phoneIndexRepositoryProvider);
      try {
        if (isNew || !await index.isRegistered(phone)) {
          await index.register(phoneE164: phone, uid: uid);
        }
      } catch (_) {
        // فشل الفهرسة لا يمنع الدخول؛ الفحص البعدي يبقى خط الدفاع.
      }
    }
  }

  /// يتحقق من الرمز المُدخل. يعيد true عند نجاح تسجيل الدخول.
  ///
  /// تسجيل الدخول بالهاتف عملية واحدة تُنشئ الحساب إن لم يوجد، لذا نتحقق
  /// بعدها من مطابقة النتيجة لنيّة المستخدم ونتراجع عند عدم التطابق.
  Future<bool> verifyOtp(String code) async {
    // اكتمال الخانات وضغط «تحقق» معاً لا يرسلان الرمز مرتين.
    if (state.isLoading) return false;
    final verificationId = _current.verificationId;
    if (verificationId == null) {
      state = AsyncValue.error(
        const AuthFailure('اطلب رمز التحقق أولاً.'),
        StackTrace.current,
      );
      return false;
    }

    final previous = _current;
    final attempt = _attempt;
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(authRepositoryProvider);
      var isNewUser = false;
      if (previous.mode == AuthMode.link) {
        await repo.linkPhone(verificationId: verificationId, code: code);
      } else {
        isNewUser = await repo.verifyOtp(
          verificationId: verificationId,
          code: code,
        );
      }
      await _confirmIntent(previous.mode, isNewUser: isNewUser);
      return previous.copyWith(verified: true);
    });
    if (attempt != _attempt) return false;
    state = result;
    return !result.hasError;
  }

  /// تسجيل جديد بالبريد برقم له حساب: يدخل صاحبه حسابه القائم بدل حساب ثانٍ.
  /// يعمل فقط حين لا ملف للحساب المفتوح على الخادم، فلا يُحذف حساب مستخدم.
  /// يعيد true إن دخل، وfalse إن لزمه الدخول برقمه من جديد، وnull إن فشل.
  Future<bool?> openLinkedAccount() async {
    if (state.isLoading) return null;
    final previous = _current;
    _attempt++;
    state = const AsyncValue.loading();
    var opened = false;
    final result = await AsyncValue.guard(() async {
      final auth = ref.read(authRepositoryProvider);
      final uid = auth.currentUserId;
      if (uid == null ||
          await ref.read(profileRepositoryProvider).fetch(uid) != null) {
        throw AuthFailure.fromCode('credential-already-in-use');
      }
      opened = await auth.switchToLinkedAccount();
      return PhoneAuthState(
        phoneE164: previous.phoneE164,
        mode: AuthMode.auto,
        verified: true,
      );
    });
    state = result;
    return result.hasError ? null : opened;
  }

  /// يمسح رسالة الخطأ عند بدء المستخدم بالتعديل.
  void clearError() {
    if (state.hasError) state = AsyncValue.data(_current);
  }
}
