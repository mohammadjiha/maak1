// مراجعة المصادقة قبل الإطلاق: فصل دور العميل عن صاحب المحطة، ونيّة كل
// محاولة دخول، وعدم إنشاء أو تعديل حسابات بالخطأ.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/app.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/data/address_repository.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/profile/application/profile_form_controller.dart';
import 'package:maak/src/features/profile/application/profile_providers.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';
import 'package:maak/src/features/reports/application/reports_providers.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = 'dev-user';

UserProfile _profile(AccountType type, {String? stationId}) => UserProfile(
      uid: _uid,
      fullName: 'صاحب الحساب',
      email: '',
      phone: '+962791234567',
      accountType: type,
      city: 'عمّان',
      district: 'القصبة',
      region: 'جبل عمّان',
      stationId: stationId,
    );

/// يسجّل أندرويد الدخول تلقائياً لمحاولة قديمة بعد أن بدأ المستخدم غيرها.
class _LateAutoVerifyRepository extends DevAuthRepository {
  final pending = <Future<void> Function()>[];

  @override
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) async {
    final session = await super.sendOtp(phoneE164);
    pending.add(() async {
      // نفس حارس FirebaseAuthRepository.verificationCompleted.
      if (isCurrent != null && !isCurrent()) return;
      final isNew = await verifyOtp(
        verificationId: session.verificationId,
        code: DevAuthRepository.devOtpCode,
      );
      await onAutoVerified?.call(isNew);
    });
    return session;
  }
}

/// عدّاد طلبات الرمز وتأخير يكفي لضغطة ثانية أثناء الإرسال/التحقق.
class _CountingRepository extends DevAuthRepository {
  int sends = 0;
  int verifies = 0;

  @override
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) {
    sends++;
    return super.sendOtp(phoneE164);
  }

  @override
  Future<bool> verifyOtp({
    required String verificationId,
    required String code,
  }) {
    verifies++;
    return super.verifyOtp(verificationId: verificationId, code: code);
  }
}

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  group('اختيار نوع خاطئ لحساب قائم', () {
    Future<(DevAuthRepository, DevProfileRepository)> pumpApp(
      WidgetTester tester, {
      required AccountType chosen,
      required AccountType actual,
    }) async {
      final prefs = await _prefs({
        'onboarding_seen': true,
        'account_type': chosen.id,
      });
      final auth = DevAuthRepository();
      final profiles = DevProfileRepository();
      await profiles.save(_profile(actual));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authRepositoryProvider.overrideWithValue(auth),
            profileRepositoryProvider.overrideWithValue(profiles),
          ],
          child: const MaakApp(),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      return (auth, profiles);
    }

    Future<void> signIn(WidgetTester tester, DevAuthRepository auth) async {
      // تأخير نسخة التطوير مؤقّت وهمي هنا: نقدّمه بالـ pump لا بالانتظار.
      unawaited(auth.verifyOtp(
        verificationId: 'dev-verification-id',
        code: DevAuthRepository.devOtpCode,
      ));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets(
        'صاحب محطة اختار «عميل»: شاشة توضيح، ونوع الحساب وملفه لا يتغيّران',
        (tester) async {
      final (auth, profiles) = await pumpApp(
        tester,
        chosen: AccountType.customer,
        actual: AccountType.stationOwner,
      );
      await signIn(tester, auth);

      expect(
        find.text(
            'اخترت «عميل»، لكن هذا الحساب مسجل بصفة صاحب محطة. يمكنك المتابعة إلى حساب محطتك.'),
        findsOneWidget,
      );
      expect(find.text('المتابعة إلى حساب محطتي'), findsOneWidget);
      final stored = await profiles.fetch(_uid);
      expect(stored!.accountType, AccountType.stationOwner);

      // تسجيل الخروج من شاشة التوضيح يعيد لاختيار النوع ولا يبقى التنبيه.
      await tester.tap(find.text('تسجيل الخروج واستخدام حساب آخر'));
      await tester.pump();
      await tester.pump();
      expect(find.text('أهلاً بك في غيث'), findsOneWidget);
      expect((await profiles.fetch(_uid))!.accountType,
          AccountType.stationOwner);
    });

    testWidgets('عميل اختار «صاحب محطة»: يتابع إلى واجهة العميل لا المحطة',
        (tester) async {
      final (auth, profiles) = await pumpApp(
        tester,
        chosen: AccountType.stationOwner,
        actual: AccountType.customer,
      );
      await signIn(tester, auth);

      expect(
        find.text('اخترت «صاحب محطة»، لكن هذا الحساب مسجل بصفة عميل. يمكنك المتابعة إلى حسابك.'),
        findsOneWidget,
      );
      await tester.tap(find.text('المتابعة إلى حسابي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('اخترت «صاحب محطة»، لكن هذا الحساب مسجل بصفة عميل. يمكنك المتابعة إلى حسابك.'),
          findsNothing);
      // لا بوابة محطة ولا شاشة «سجّل محطتك» لعميل.
      expect(find.text('سجّل محطتك'), findsNothing);
      expect(find.text('إنشاء محطتي وإرسال الطلب'), findsNothing);
      expect((await profiles.fetch(_uid))!.accountType, AccountType.customer);
    });

    testWidgets('النوع المختار مطابق للحساب: لا شاشة توضيح', (tester) async {
      final (auth, _) = await pumpApp(
        tester,
        chosen: AccountType.customer,
        actual: AccountType.customer,
      );
      await signIn(tester, auth);
      expect(find.textContaining('هذا الحساب مسجل بصفة'), findsNothing);
    });
  });

  group('ملف الحساب ونوعه على الخادم هما المرجع', () {
    test('«أكمل بياناتك» لا تكتب فوق ملف قائم ولا تغيّر نوعه', () async {
      final prefs = await _prefs();
      final auth = DevAuthRepository();
      final profiles = DevProfileRepository();
      final addresses = DevAddressRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        addressRepositoryProvider.overrideWithValue(addresses),
      ]);
      addTearDown(container.dispose);
      await auth.signInWithEmail(email: 'o@x.com', password: 'secret1');
      await profiles.save(_profile(AccountType.stationOwner));

      final ok = await container
          .read(profileFormControllerProvider.notifier)
          .submit(
            fullName: 'شخص آخر',
            accountType: AccountType.customer,
            city: 'إربد',
            district: 'القصبة',
            region: 'أ',
          );

      expect(ok, isTrue);
      final stored = await profiles.fetch(_uid);
      expect(stored!.accountType, AccountType.stationOwner);
      expect(stored.fullName, 'صاحب الحساب');
      // لا عنوان عميل يُضاف لحساب صاحب محطة.
      expect(await addresses.watch(_uid).first, isEmpty);
    });

    test('الحساب الجديد يُنشأ بالنوع المختار مرة واحدة', () async {
      final prefs = await _prefs();
      final auth = DevAuthRepository();
      final profiles = DevProfileRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
      ]);
      addTearDown(container.dispose);
      await auth.signInWithEmail(email: 'n@x.com', password: 'secret1');
      final form = container.read(profileFormControllerProvider.notifier);

      // ضغطتان متتاليتان على «إنشاء الحساب».
      final results = await Future.wait([
        form.submit(
          fullName: 'محطة جديدة',
          accountType: AccountType.stationOwner,
          city: 'عمّان',
          district: 'القصبة',
          region: 'أ',
        ),
        form.submit(
          fullName: 'محطة جديدة',
          accountType: AccountType.customer,
          city: 'عمّان',
          district: 'القصبة',
          region: 'أ',
        ),
      ]);
      expect(results.where((r) => r), hasLength(1));
      expect((await profiles.fetch(_uid))!.accountType,
          AccountType.stationOwner);
    });

    test('صاحب محطة مربوط بمحطة بمعرّف آخر يحتفظ بها', () async {
      final prefs = await _prefs();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        firebaseReadyProvider.overrideWithValue(true),
        currentProfileProvider.overrideWith((ref) => Stream.value(
            _profile(AccountType.stationOwner, stationId: 'legacy-station'))),
      ]);
      addTearDown(container.dispose);
      container.listen(ownerStationIdProvider, (_, _) {});
      await container.read(currentProfileProvider.future);
      expect(container.read(ownerStationIdProvider), 'legacy-station');
    });

    test('العميل لا محطة له ولو كتب stationId في ملفه', () async {
      final prefs = await _prefs();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        firebaseReadyProvider.overrideWithValue(true),
        currentProfileProvider.overrideWith((ref) => Stream.value(
            _profile(AccountType.customer, stationId: 'victim'))),
      ]);
      addTearDown(container.dispose);
      container.listen(ownerStationIdProvider, (_, _) {});
      await container.read(currentProfileProvider.future);
      expect(container.read(ownerStationIdProvider), isNull);
    });
  });

  group('محاولة الدخول بالهاتف', () {
    test('تحقق تلقائي متأخر لرقم تركه المستخدم لا يسجّل الدخول', () async {
      final prefs = await _prefs();
      final repo = _LateAutoVerifyRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);

      await controller.sendOtp('+962791111111', mode: AuthMode.auto);
      // رجع وعدّل الرقم قبل أن يلتقط أندرويد رسالة الرقم الأول.
      await controller.sendOtp('+962792222222', mode: AuthMode.auto);
      await repo.pending.first();

      expect(repo.currentUserId, isNull);
      expect(container.read(phoneAuthControllerProvider).value?.phoneE164,
          '+962792222222');
    });

    test('بدء محاولة جديدة يُبطل تحقق المحاولة السابقة', () async {
      final prefs = await _prefs();
      final repo = _LateAutoVerifyRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);

      await controller.sendOtp('+962791111111', mode: AuthMode.auto);
      controller.reset();
      await repo.pending.single();

      expect(repo.currentUserId, isNull);
      expect(container.read(phoneAuthControllerProvider).value?.codeSent,
          isFalse);
    });

    test('ضغطتان على الإرسال أو التحقق: طلب واحد فقط', () async {
      final prefs = await _prefs();
      final repo = _CountingRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);

      await Future.wait([
        controller.sendOtp('+962791234567', mode: AuthMode.auto),
        controller.sendOtp('+962791234567', mode: AuthMode.auto),
      ]);
      expect(repo.sends, 1);

      await Future.wait([
        controller.verifyOtp(DevAuthRepository.devOtpCode),
        controller.verifyOtp(DevAuthRepository.devOtpCode),
      ]);
      expect(repo.verifies, 1);
    });

    test('رمز خاطئ ثم صحيح: المحاولة تكمل بنفس الرقم', () async {
      final prefs = await _prefs();
      final repo = DevAuthRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);
      await controller.sendOtp('+962791234567', mode: AuthMode.auto);
      expect(await controller.verifyOtp('000000'), isFalse);
      expect(repo.currentUserId, isNull);
      controller.clearError();
      expect(await controller.verifyOtp(DevAuthRepository.devOtpCode), isTrue);
      expect(container.read(phoneAuthControllerProvider).value?.phoneE164,
          '+962791234567');
    });

    test('السلة لا تنتقل من حساب لآخر على نفس الجهاز', () async {
      final prefs = await _prefs();
      final users = StreamController<String?>();
      addTearDown(users.close);
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authStateProvider.overrideWith((ref) => users.stream),
      ]);
      addTearDown(container.dispose);
      container.listen(cartProvider('st'), (_, _) {});
      users.add('first');
      await Future<void>.delayed(Duration.zero);
      container
          .read(cartProvider('st').notifier)
          .setQuantity(demoProducts.first, 2);
      expect(container.read(cartProvider('st')), hasLength(1));
      users.add('second');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(cartProvider('st')), isEmpty);
    });

    test('الاستعادة برقم غير مسجّل لا تنشئ حساباً', () async {
      final prefs = await _prefs({'account_type': 'station_owner'});
      final repo = DevAuthRepository();
      final profiles = DevProfileRepository();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
        profileRepositoryProvider.overrideWithValue(profiles),
      ]);
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);

      // «نسيت كلمة المرور ← برقم الهاتف» يفتح وضع الدخول.
      expect(
        await controller.sendOtp('+962798888888', mode: AuthMode.signIn),
        isTrue,
      );
      expect(await controller.verifyOtp(DevAuthRepository.devOtpCode), isFalse);
      expect(repo.currentUserId, isNull);
      expect(await profiles.fetch(_uid), isNull);
    });
  });

  group('تحميل الملف الشخصي', () {
    test('بلا أي رد خلال المهلة: خطأ قابل لإعادة المحاولة لا انتظار دائم',
        () async {
      final never = StreamController<int>();
      addTearDown(never.close);
      final events = <Object>[];
      final sub = firstEventTimeout(
        never.stream,
        const Duration(milliseconds: 50),
      ).listen(events.add, onError: events.add);
      addTearDown(sub.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(events.single, isA<TimeoutException>());
    });

    test('المهلة على أول حدث فقط', () async {
      final source = StreamController<int>();
      addTearDown(source.close);
      final events = <Object>[];
      final sub = firstEventTimeout(
        source.stream,
        const Duration(milliseconds: 50),
      ).listen(events.add, onError: events.add);
      addTearDown(sub.cancel);
      source.add(1);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      source.add(2);
      await Future<void>.delayed(Duration.zero);
      expect(events, [1, 2]);
    });
  });
}
