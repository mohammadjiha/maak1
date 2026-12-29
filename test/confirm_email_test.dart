// تأكيد البريد: العميل لا يدخل قبله، وصاحب المحطة لا تتوثّق محطته قبله.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/app.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/data/address_repository.dart';
import 'package:maak/src/features/admin/application/admin_providers.dart';
import 'package:maak/src/features/admin/domain/admin_doc.dart';
import 'package:maak/src/features/admin/presentation/sections/admin_kyc_screen.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/presentation/confirm_email_screen.dart';
import 'package:maak/src/features/home/presentation/customer_shell.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/profile/application/profile_form_controller.dart';
import 'package:maak/src/features/profile/application/profile_providers.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';
import 'package:maak/src/features/stations/application/station_owner_providers.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/station.dart';
import 'package:maak/src/features/stations/presentation/owner_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = 'dev-user';

class _Auth extends DevAuthRepository {
  bool confirmed = false;

  /// فتح الرابط من البريد: يعرفه التطبيق بعد التحديث من الخادم فقط.
  bool linkOpened = false;
  int sent = 0;
  bool failSend = false;

  @override
  bool get isEmailVerified => confirmed;

  @override
  Future<bool> reloadEmailVerified() async => confirmed = linkOpened;

  @override
  Future<void> sendEmailVerification() async {
    if (failSend) throw AuthFailure.fromCode('too-many-requests');
    sent++;
  }
}

class _Stations extends DevStationRepository {
  final confirmed = <String>[];

  @override
  Future<void> confirmOwnerEmail(String stationId) async =>
      confirmed.add(stationId);
}

Station _station({bool emailVerified = false, bool verified = false}) =>
    Station.fromMap(_uid, {
      'name': 'محطة الندى',
      'ownerId': _uid,
      'isVerified': verified,
      'ownerEmailVerified': emailVerified,
    });

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late SharedPreferences prefs;
  late _Auth auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues(
        {'onboarding_seen': true, 'account_type': 'customer'});
    prefs = await SharedPreferences.getInstance();
    auth = _Auth();
  });

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(600, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('العميل', () {
    Future<void> openApp(WidgetTester tester) async {
      bigScreen(tester);
      final profiles = DevProfileRepository();
      await profiles.save(const UserProfile(
        uid: _uid,
        fullName: 'عميل جديد',
        email: 'c@x.com',
        phone: '',
        accountType: AccountType.customer,
        city: 'العاصمة',
        district: 'قصبة عمان',
        region: 'زهران',
      ));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
        ],
        child: const MaakApp(),
      ));
      await _settle(tester);
      unawaited(
          auth.registerWithEmail(email: 'c@x.com', password: 'secret1'));
      await _settle(tester);
    }

    testWidgets('لا يدخل قبل التأكيد، ويدخل بعد فتح الرابط', (tester) async {
      await openApp(tester);
      expect(find.byType(ConfirmEmailScreen), findsOneWidget);
      expect(find.byType(CustomerShell), findsNothing);

      // ضغط قبل فتح الرابط: يبقى مكانه مع رسالة.
      await tester.tap(find.text('أكّدت بريدي'));
      await _settle(tester);
      expect(find.textContaining('لم يتأكد بريدك بعد'), findsOneWidget);
      expect(find.byType(CustomerShell), findsNothing);

      auth.linkOpened = true;
      await tester.tap(find.text('أكّدت بريدي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ConfirmEmailScreen), findsNothing);
      expect(find.byType(CustomerShell), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('الرجوع للتطبيق بعد فتح الرابط يُدخله بلا ضغط',
        (tester) async {
      await openApp(tester);
      auth.linkOpened = true;
      tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CustomerShell), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('إعادة الإرسال مرة ثم انتظار، والخطأ يظهر', (tester) async {
      await openApp(tester);
      auth.failSend = true;
      await tester.tap(find.text('إعادة إرسال الرابط'));
      await _settle(tester);
      expect(find.textContaining('محاولات كثيرة'), findsOneWidget);
      auth.failSend = false;
      await tester.tap(find.text('إعادة إرسال الرابط'));
      await tester.pump();
      expect(auth.sent, 1);
      expect(find.textContaining('إعادة الإرسال بعد'), findsOneWidget);
      await tester.tap(find.textContaining('إعادة الإرسال بعد'));
      expect(auth.sent, 1);
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 61; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('إعادة إرسال الرابط'), findsOneWidget);
    });
  });

  group('إنشاء الملف يرسل الرابط', () {
    for (final type in AccountType.values) {
      for (final fails in [false, true]) {
        test('${type.id}${fails ? ' ولو تعذّر الإرسال ينجح التسجيل' : ''}',
            () async {
          final profiles = DevProfileRepository();
          final c = ProviderContainer(overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authRepositoryProvider.overrideWithValue(auth),
            profileRepositoryProvider.overrideWithValue(profiles),
            addressRepositoryProvider
                .overrideWithValue(DevAddressRepository()),
          ]);
          addTearDown(c.dispose);
          await auth.registerWithEmail(email: 'n@x.com', password: 'secret1');
          auth.failSend = fails;
          final ok =
              await c.read(profileFormControllerProvider.notifier).submit(
                    fullName: 'حساب جديد',
                    accountType: type,
                    city: 'عمّان',
                    district: 'القصبة',
                    region: 'أ',
                  );
          expect(ok, isTrue);
          expect(auth.sent, fails ? 0 : 1);
          expect((await profiles.fetch(_uid))!.accountType, type);
        });
      }
    }
  });

  group('صاحب المحطة', () {
    Future<_Stations> openGate(WidgetTester tester, Station station) async {
      bigScreen(tester);
      final stations = _Stations();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(auth),
          stationRepositoryProvider.overrideWithValue(stations),
          myStationProvider.overrideWith((ref) => Stream.value(station)),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OwnerGate(),
          ),
        ),
      ));
      await _settle(tester);
      return stations;
    }

    testWidgets('بريد غير مؤكد: تظهر البطاقة ولا يُسجَّل التأكيد',
        (tester) async {
      final stations = await openGate(tester, _station());
      expect(find.text('بريدك غير مؤكّد'), findsOneWidget);
      expect(stations.confirmed, isEmpty);
    });

    testWidgets('فتح الرابط ثم الشاشة: يُسجَّل التأكيد على محطته',
        (tester) async {
      auth.linkOpened = true;
      final stations = await openGate(tester, _station());
      expect(stations.confirmed, [_uid]);
    });

    testWidgets('بريد مؤكد: لا بطاقة، والخطوة منجزة', (tester) async {
      await openGate(tester, _station(emailVerified: true));
      expect(find.text('بريدك غير مؤكّد'), findsNothing);
      expect(find.text('بريدك مؤكّد'), findsOneWidget);
    });
  });

  group('المشرف', () {
    for (final confirmed in [false, true]) {
      testWidgets(
          confirmed
              ? 'بريد المالك مؤكد: زر القبول مفعّل'
              : 'بريد المالك غير مؤكد: زر القبول معطّل والسبب ظاهر',
          (tester) async {
        tester.view.physicalSize = const Size(600, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final station = _station(emailVerified: confirmed);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            adminStationsProvider
                .overrideWith((ref) => Stream.value([station])),
            adminStationDocsProvider
                .overrideWith((ref) => Stream.value(const {})),
            adminDocProvider
                .overrideWith((ref, path) => Stream<AdminDoc?>.value(null)),
            adminSubCollectionProvider.overrideWith(
                (ref, path) async => const <AdminDoc>[]),
          ],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: AdminKycReviewScreen(stationId: _uid),
            ),
          ),
        ));
        await _settle(tester);
        final approve = tester.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('قبول المحطة وتوثيقها'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ));
        expect(approve.enabled, confirmed);
        expect(find.textContaining('لا يمكن توثيق المحطة قبل'),
            confirmed ? findsNothing : findsOneWidget);
        expect(find.text(confirmed ? 'مؤكّد' : 'غير مؤكّد'), findsOneWidget);
      });
    }
  });

  test('حفظ بيانات المحطة لا يكتب حالة تأكيد البريد', () {
    final station = _station(emailVerified: true);
    expect(station.copyWith(name: 'اسم').ownerEmailVerified, isTrue);
    expect(station.toMap().containsKey('ownerEmailVerified'), isFalse);
  });
}
