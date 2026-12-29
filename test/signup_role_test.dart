// حساب جديد من مسار المحطة يبقى حساب محطة من أول لحظة (والعميل كذلك)، ولو
// وصل توكن الإشعارات قبل اكتمال الملف.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/app.dart';
import 'package:maak/src/core/notifications/notifications_service.dart';
import 'package:maak/src/core/notifications/push_service.dart';
import 'package:maak/src/features/account_type/application/account_type_providers.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/data/address_repository.dart';
import 'package:maak/src/features/admin/application/admin_providers.dart';
import 'package:maak/src/features/alerts/application/alerts_providers.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/profile/application/account_deletion_controller.dart';
import 'package:maak/src/features/profile/application/profile_providers.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';
import 'package:maak/src/features/profile/presentation/profile_completion_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// يتصرّف مثل Firestore: كتابة توكن على ملف غير موجود تظهر محلياً كملف ناقص
/// بلا نوع حساب، ثم يرفضها الخادم فيختفي الملف.
class _Profiles implements ProfileRepository {
  final _events = StreamController<UserProfile?>.broadcast();
  UserProfile? created;

  @override
  Stream<UserProfile?> watch(String uid) async* {
    yield null;
    yield* _events.stream;
  }

  Future<void> tokenWrite(String uid) async {
    // توكن FCM يصل بعد لحظات من الدخول، و«أكمل بياناتك» ظاهرة.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (created != null) return;
    _events.add(UserProfile.fromMap(uid, {
      'fcmTokens': ['t'],
    }));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _events.add(null);
  }

  // لا نبثّ الملف بعد الحفظ: واجهات ما بعد التسجيل تحتاج Firebase حقيقياً.
  @override
  Future<bool> createIfAbsent(UserProfile profile) async {
    if (created != null) return false;
    created = profile;
    return true;
  }

  @override
  Future<UserProfile?> fetch(String uid) async => created;

  @override
  Future<void> save(UserProfile profile) async => created = profile;
}

class _Push extends PushService {
  _Push(this._profiles) : super(NotificationsService());
  final _Profiles _profiles;

  @override
  Stream<String> get openedPayloads => const Stream.empty();

  @override
  Future<void> saveTokenForUser(String uid) => _profiles.tokenWrite(uid);

  @override
  Future<void> forgetDevice() async {}
}

void main() {
  late SharedPreferences prefs;
  late DevAuthRepository auth;
  late _Profiles profiles;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        firebaseReadyProvider.overrideWithValue(true),
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        addressRepositoryProvider.overrideWithValue(DevAddressRepository()),
        notificationsServiceProvider.overrideWithValue(NotificationsService()),
        pushServiceProvider.overrideWithValue(_Push(profiles)),
        isAdminProvider.overrideWith((ref) async => false),
        accountDeletedProvider.overrideWith((ref) async => false),
      ],
      child: const MaakApp(),
    ));
    await settle(tester);
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'onboarding_seen': true});
    prefs = await SharedPreferences.getInstance();
    auth = DevAuthRepository();
    profiles = _Profiles();
    await launch(tester);
  }

  /// النوع ← إنشاء حساب ← بريد وكلمة مرور ← «أكمل بياناتك».
  Future<void> signUp(WidgetTester tester, AccountType type) async {
    await tester.tap(find.text(type.title));
    await settle(tester);
    await tester.tap(find.text('إنشاء حساب'));
    await settle(tester);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'new@x.com');
    await tester.enterText(fields.at(1), 'secret1');
    await tester.enterText(fields.at(2), 'secret1');
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pump();
    // كل إطار: لا تظهر رسالة «هذا حساب عميل/محطة» ولو للحظة.
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('هذا الحساب مسجل بصفة'), findsNothing);
    }
    expect(find.byType(ProfileCompletionScreen), findsOneWidget);
  }

  Future<void> pick(WidgetTester tester, int index) async {
    final menu = find.byType(DropdownButtonFormField<String>).at(index);
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await settle(tester);
    await tester.tap(
      find.byType(DropdownMenuItem<String>).last,
      warnIfMissed: false,
    );
    await settle(tester);
  }

  Future<void> complete(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, 'اسم جديد');
    for (var i = 0; i < 3; i++) {
      await pick(tester, i);
    }
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('إنشاء الحساب'));
    await settle(tester);
  }

  for (final type in AccountType.values) {
    testWidgets('حساب جديد كامل من مسار «${type.title}»', (tester) async {
      await start(tester);
      await signUp(tester, type);
      expect(find.text(type.title), findsOneWidget);
      await complete(tester);
      expect(profiles.created?.accountType, type);
      expect(profiles.created?.fullName, 'اسم جديد');
    });

    testWidgets('إغلاق التطبيق قبل إكمال البيانات: «${type.title}»',
        (tester) async {
      await start(tester);
      await signUp(tester, type);
      // تشغيل جديد بنفس الجلسة وتفضيلات الجهاز.
      await launch(tester);
      await settle(tester);
      expect(find.byType(ProfileCompletionScreen), findsOneWidget);
      expect(find.textContaining('هذا الحساب مسجل بصفة'), findsNothing);
      await complete(tester);
      expect(profiles.created?.accountType, type);
    });
  }

  testWidgets('تغيير النوع من «أكمل بياناتك» قبل الحفظ يُحترم', (tester) async {
    await start(tester);
    await signUp(tester, AccountType.customer);
    await tester.tap(find.text('تغيير'));
    await settle(tester);
    await tester.tap(find.text('صاحب محطة'));
    await settle(tester);
    await complete(tester);
    expect(profiles.created?.accountType, AccountType.stationOwner);
  });

  testWidgets('خرج قبل الإكمال ودخل من النوع الآخر: النوع الأخير', (tester) async {
    await start(tester);
    await signUp(tester, AccountType.customer);
    unawaited(auth.signOut());
    await settle(tester);
    await tester.tap(find.text('صاحب محطة'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).at(0), 'new@x.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret1');
    await tester.tap(find.text('تسجيل الدخول'));
    await settle(tester);
    await settle(tester);
    await complete(tester);
    expect(profiles.created?.accountType, AccountType.stationOwner);
  });

  for (final type in AccountType.values) {
    testWidgets('بريد مسجّل لا يُنشأ مرة ثانية من مسار «${type.title}»',
        (tester) async {
      await start(tester);
      unawaited(
          auth.registerWithEmail(email: 'new@x.com', password: 'secret1'));
      await settle(tester);
      unawaited(auth.signOut());
      await settle(tester);
      await tester.tap(find.text(type.title));
      await settle(tester);
      await tester.tap(find.text('إنشاء حساب'));
      await settle(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'new@x.com');
      await tester.enterText(fields.at(1), 'another1');
      await tester.enterText(fields.at(2), 'another1');
      await tester.tap(find.text('إنشاء الحساب'));
      await settle(tester);
      expect(find.text('تسجيل الدخول بهذا البريد'), findsOneWidget);
      expect(auth.currentUserId, isNull);
      expect(profiles.created, isNull);
    });
  }

  testWidgets('نوع غير معروف على الجهاز: يُسأل ولا يُفترض «عميل»',
      (tester) async {
    await start(tester);
    // جلسة باقية (آيفون بعد إعادة التثبيت) بلا تفضيلات محفوظة.
    unawaited(auth.registerWithEmail(email: 'new@x.com', password: 'secret1'));
    await settle(tester);
    expect(prefs.getString('account_type'), isNull);
    expect(find.text('اختر نوع حسابك'), findsOneWidget);
    await complete(tester);
    expect(profiles.created, isNull);
    await tester.tap(find.text('اختيار'));
    await settle(tester);
    await tester.tap(find.text('صاحب محطة'));
    await settle(tester);
    await tester.tap(find.text('إنشاء الحساب'));
    await settle(tester);
    expect(profiles.created?.accountType, AccountType.stationOwner);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileCompletionScreen)));
    expect(container.read(accountTypeProvider), AccountType.stationOwner);
  });

  group('ملف محلي ناقص لم يؤكده الخادم', () {
    test('يُتجاهل، فلا يُقرأ الحساب الجديد كعميل', () {
      expect(isUnconfirmedStub({'fcmTokens': []}, hasPendingWrites: true),
          isTrue);
      expect(isUnconfirmedStub(null, hasPendingWrites: false), isFalse);
      expect(
          isUnconfirmedStub({'accountType': 'station_owner'},
              hasPendingWrites: true),
          isFalse);
      // ملف قديم على الخادم بلا نوع: يبقى يُقرأ كما كان.
      expect(isUnconfirmedStub({'fullName': 'قديم'}, hasPendingWrites: false),
          isFalse);
    });
  });
}
