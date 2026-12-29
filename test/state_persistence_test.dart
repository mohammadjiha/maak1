// حفظ الحالة واستعادتها: «تذكرني»، التخزين الموحّد لكل حساب، آخر شاشة،
// مسودة إتمام الطلب، مطابقة طلب انقطع ردّه، وعزل الحسابات.
//
// الأرقام في أسماء الاختبارات تشير لسيناريوهات قائمة الفحص في الطلب.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/persistence/draft_autosaver.dart';
import 'package:maak/src/core/persistence/form_draft.dart';
import 'package:maak/src/core/persistence/local_store.dart';
import 'package:maak/src/core/persistence/screen_journal.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/remember_me.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/restoration/last_screen_restorer.dart';
import 'package:maak/src/features/restoration/pending_checkout_reconciler.dart';
import 'package:maak/src/features/restoration/saved_data.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/checkout_draft.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  street: 'شارع الملك فيصل',
  building: '32',
  floor: '3',
  apartment: '8',
  landmark: '',
  phone: '0791234567',
  latitude: 31.95,
  longitude: 35.9,
);

Station _station(String id, {bool blocked = false}) => Station(
  id: id,
  name: 'محطة $id',
  city: 'العاصمة',
  region: 'زهران',
  latitude: 31.95,
  longitude: 35.9,
  rating: 4.5,
  ratingCount: 10,
  deliveryFee: 0.5,
  minOrderGallons: 0,
  etaMinFrom: 20,
  etaMinTo: 40,
  isOpen: true,
  isVerified: true,
  blocked: blocked,
);

Product _product(String id, double price) => Product(
  id: id,
  name: 'منتج $id',
  description: '',
  price: price,
  category: ProductCategory.bottle,
  isAvailable: true,
);

final _a = _station('st-a');
final _b = _station('st-b');
final _c = _station('st-c');
final _a1 = _product('p1', 2.5);
final _b1 = _product('p2', 1.0);
final _c1 = _product('p3', 3.0);

/// الطلب يصل للخادم في المرة الأولى، لكن الرد يضيع (انقطاع أو إغلاق).
class _LostReply extends DevOrderRepository {
  int calls = 0;
  final ids = <String>{};

  @override
  Future<String> place(Order order) async {
    calls++;
    final id = await super.place(order);
    ids.add(id);
    if (calls == 1) throw Exception('انقطع الاتصال');
    return id;
  }
}

/// الإرسال يفشل قبل الوصول للخادم.
class _NeverReaches extends DevOrderRepository {
  @override
  Future<String> place(Order order) async => throw Exception('بلا إنترنت');
}

void main() {
  late SharedPreferences prefs;
  late DevAuthRepository auth;
  late DevStationRepository stations;
  late DevOrderRepository orders;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    auth = DevAuthRepository();
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    stations = DevStationRepository();
    for (final s in [_a, _b, _c]) {
      await stations.saveStation(s);
    }
    await stations.saveProduct(_a.id, _a1);
    await stations.saveProduct(_b.id, _b1);
    await stations.saveProduct(_c.id, _c1);
    orders = DevOrderRepository();
    StartupIntent.reset();
  });

  List<Override> overrides() => [
    sharedPreferencesProvider.overrideWithValue(prefs),
    authRepositoryProvider.overrideWithValue(auth),
    stationRepositoryProvider.overrideWithValue(stations),
    orderRepositoryProvider.overrideWithValue(orders),
    selectedAddressProvider.overrideWithValue(_address),
  ];

  Future<ProviderContainer> open() async {
    final c = ProviderContainer(overrides: overrides());
    c.listen(authStateProvider, (_, _) {});
    c.listen(stationCartsProvider, (_, _) {});
    c.listen(screenJournalProvider, (_, _) {});
    await c.read(authStateProvider.future);
    return c;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 5));

  group('التخزين الموحّد (LocalStore)', () {
    test('51: كل حساب يقرأ سجلاته وحده', () async {
      final store = LocalStore(prefs);
      await store.write('A', StoreNamespace.checkoutDraft, 'st-a', {
        'note': 'x',
      });
      expect(
        store.read('A', StoreNamespace.checkoutDraft, 'st-a')!.data['note'],
        'x',
      );
      expect(store.read('B', StoreNamespace.checkoutDraft, 'st-a'), isNull);
      expect(store.idsIn('B', StoreNamespace.checkoutDraft), isEmpty);
    });

    test('مدة الصلاحية: ما تجاوزها لا يُقرأ ويُحذف', () async {
      var now = DateTime(2026, 1, 1, 10);
      final store = LocalStore(prefs, clock: () => now);
      await store.write('A', StoreNamespace.lastScreen, 'customer', {'k': 1});
      now = now.add(const Duration(hours: 23));
      expect(store.read('A', StoreNamespace.lastScreen, 'customer'), isNotNull);
      now = now.add(const Duration(hours: 2));
      expect(store.read('A', StoreNamespace.lastScreen, 'customer'), isNull);
      expect(prefs.getKeys().where((k) => k.startsWith('ls1.')), isEmpty);
    });

    test('58: تغيّر نسخة البيانات بعد تحديث يُسقط المحفوظ القديم', () async {
      final store = LocalStore(prefs);
      await store.write('A', StoreNamespace.productDraft, 'new', {'n': 1});
      expect(
        store.read('A', StoreNamespace.productDraft, 'new', version: 2),
        isNull,
      );
      // سجل تالف (كتابة انقطعت) لا يكسر شيئاً.
      await prefs.setString(
        LocalStore.keyOf('A', StoreNamespace.chatDraft, 't'),
        '{bad json',
      );
      expect(store.read('A', StoreNamespace.chatDraft, 't'), isNull);
    });

    test('53: الحقول الحساسة لا تُحفظ أبداً', () async {
      for (final k in [
        'password',
        'currentPassword',
        'otp',
        'smsCode',
        'verificationId',
        'cvv',
        'card_number',
        'idToken',
        'pin',
      ]) {
        expect(isSensitiveFieldName(k), isTrue, reason: k);
      }
      for (final k in ['note', 'floorNumber', 'price', 'phone', 'mapPin']) {
        expect(isSensitiveFieldName(k), isFalse, reason: k);
      }
      final store = LocalStore(prefs);
      // الحارس يفشل بصوت عالٍ في التطوير والاختبار.
      expect(
        () => store.write('A', StoreNamespace.chatDraft, 't', {
          'text': 'hi',
          'password': 'secret1',
        }),
        throwsA(isA<AssertionError>()),
      );
      expect(prefs.getKeys().any((k) => k.contains('chatDraft')), isFalse);
    });

    test('purgeExpired ينظّف كل الحسابات، وclearUser مساحات محددة', () async {
      var now = DateTime(2026, 1, 1);
      final store = LocalStore(prefs, clock: () => now);
      await store.write('A', StoreNamespace.chatDraft, 't', {'text': 'a'});
      await store.write('B', StoreNamespace.productDraft, 'new', {'n': 1});
      now = now.add(const Duration(days: 8));
      expect(await store.purgeExpired(), 1); // مسودة الرسالة (7 أيام) فقط
      expect(store.read('B', StoreNamespace.productDraft, 'new'), isNotNull);

      await store.write('B', StoreNamespace.lastScreen, 'customer', {'x': 1});
      await store.clearUser('B', namespaces: {StoreNamespace.lastScreen});
      expect(store.read('B', StoreNamespace.lastScreen, 'customer'), isNull);
      expect(store.read('B', StoreNamespace.productDraft, 'new'), isNotNull);
    });
  });

  group('«تذكرني» والجلسة', () {
    test('01-03: مفعّل: البريد محفوظ والجلسة تبقى عند إعادة الفتح', () async {
      final r = RememberMe(prefs);
      expect(r.enabled, isTrue, reason: 'الافتراضي مفعّل');
      await r.onSignedIn(uid: 'u1', email: ' a@x.com ', remember: true);
      expect(r.rememberedEmail, 'a@x.com');
      expect(r.shouldEndOnColdStart('u1'), isFalse);
      // لا كلمة مرور في أي مفتاح.
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('secret1')));
      }
    });

    test(
      '05: معطّل: البريد لا يُحفظ والجلسة تنتهي عند الإقلاع البارد',
      () async {
        final r = RememberMe(prefs);
        await r.onSignedIn(uid: 'u1', email: 'a@x.com', remember: true);
        await r.onSignedIn(uid: 'u1', email: 'a@x.com', remember: false);
        expect(r.rememberedEmail, isEmpty);
        expect(r.shouldEndOnColdStart('u1'), isTrue);
        // حساب آخر على نفس الجهاز لا يتأثر.
        expect(r.shouldEndOnColdStart('u2'), isFalse);
        await r.onSignedOut();
        expect(r.shouldEndOnColdStart('u1'), isFalse);
      },
    );

    test('05: سياسة الإقلاع تُخرج جلسة «تذكرني» المعطّل قبل أي شاشة', () async {
      await RememberMe(
        prefs,
      ).onSignedIn(uid: 'dev-user', email: 'a@x.com', remember: false);
      final c = await open();
      addTearDown(c.dispose);
      expect(await c.read(coldStartSessionPolicyProvider.future), isTrue);
      expect(auth.currentUserId, isNull);
    });

    test('02: سياسة الإقلاع لا تمسّ جلسة «تذكرني» المفعّل', () async {
      await RememberMe(
        prefs,
      ).onSignedIn(uid: 'dev-user', email: 'a@x.com', remember: true);
      final c = await open();
      addTearDown(c.dispose);
      await c.read(coldStartSessionPolicyProvider.future);
      expect(auth.currentUserId, 'dev-user');
    });

    test(
      '06، 49: الخروج يمسح آخر شاشة والرسائل، ويُبقي المسودات للحساب',
      () async {
        // نفس توصيل التطبيق: الخروج يمرّ بمسح حالة الجلسة.
        late ProviderContainer c;
        final wired = DevAuthRepository(
          beforeSignOut: () =>
              clearSessionStateOnSignOut(c.read, auth.currentUserId),
        );
        await wired.registerWithEmail(email: 'a@x.com', password: 'secret1');
        auth = wired;
        c = await open();
        addTearDown(c.dispose);
        final store = c.read(localStoreProvider);
        await store.write('dev-user', StoreNamespace.lastScreen, 'customer', {
          'kind': 'station',
        });
        await store.write('dev-user', StoreNamespace.chatDraft, 't', {
          'text': 'x',
        });
        await store.write('dev-user', StoreNamespace.checkoutDraft, _a.id, {
          'note': 'n',
        });
      await c.read(authRepositoryProvider).signOut();

        expect(
          store.read('dev-user', StoreNamespace.lastScreen, 'customer'),
          isNull,
        );
        expect(store.read('dev-user', StoreNamespace.chatDraft, 't'), isNull);
        expect(
          store.read('dev-user', StoreNamespace.checkoutDraft, _a.id),
          isNotNull,
          reason: 'تعود لصاحبها وحده إن دخل من جديد',
        );
      },
    );
  });

  group('آخر شاشة', () {
    test('ScreenRef يُحفظ معرّفات فقط، ونوع مجهول لا يُستعاد', () {
      const ref = ScreenRef(ScreenKind.product, {
        'station': 's',
        'product': 'p',
      });
      expect(ScreenRef.fromJson(ref.toJson()), ref);
      expect(ScreenRef.fromJson({'kind': 'adminUsers', 'ids': {}}), isNull);
    });

    test('11-12: فتح شاشة وإغلاقها يحفظ أعلى شاشة لنفس الدور', () async {
      final c = await open();
      addTearDown(c.dispose);
      final j = c.read(screenJournalProvider.notifier);
      final t1 = j.push(
        JournalRole.customer,
        ScreenRef(ScreenKind.station, {'station': _a.id}),
      );
      final t2 = j.push(
        JournalRole.customer,
        ScreenRef(ScreenKind.stationCart, {'station': _a.id}),
      );
      await settle();
      expect(j.saved(JournalRole.customer)!.kind, ScreenKind.stationCart);
      expect(j.saved(JournalRole.owner), isNull);
      j.remove(t2);
      await settle();
      expect(j.saved(JournalRole.customer)!.kind, ScreenKind.station);
      j.remove(t1);
      await settle();
      // رجع للرئيسية: لا شيء يُستعاد غير التبويب.
      expect(j.saved(JournalRole.customer), isNull);
    });

    test('12: محطة موجودة تُستعاد بشاشتها', () async {
      final c = await open();
      addTearDown(c.dispose);
      final plan = await planRestore(
        c.read,
        JournalRole.customer,
        ScreenRef(ScreenKind.station, {'station': _a.id}),
      );
      expect(plan.screens, hasLength(1));
      expect(plan.message, isNull);
    });

    test('21: محطة حُذفت أو حُظرت: لا تُفتح، ورسالة واضحة', () async {
      await stations.saveStation(_station('st-a', blocked: true));
      final c = await open();
      addTearDown(c.dispose);
      final plan = await planRestore(
        c.read,
        JournalRole.customer,
        ScreenRef(ScreenKind.station, {'station': _a.id}),
      );
      expect(plan.screens, isEmpty);
      expect(plan.message, contains(kRestoreFailed));

      final gone = await planRestore(
        c.read,
        JournalRole.customer,
        const ScreenRef(ScreenKind.station, {'station': 'none'}),
      );
      expect(gone.screens, isEmpty);
    });

    test('13، 21: منتج حُذف: نرجع لصفحة محطته', () async {
      final c = await open();
      addTearDown(c.dispose);
      final plan = await planRestore(
        c.read,
        JournalRole.customer,
        ScreenRef(ScreenKind.product, {'station': _a.id, 'product': 'gone'}),
      );
      expect(plan.screens, hasLength(1));
      expect(plan.message, contains('لم يعد متوفراً'));
    });

    test('15: سلة المحطة: تُستعاد إن بقي فيها شيء، وإلا صفحة المحطة', () async {
      final c = await open();
      addTearDown(c.dispose);
      final ref = ScreenRef(ScreenKind.stationCart, {'station': _a.id});
      expect(
        (await planRestore(c.read, JournalRole.customer, ref)).screens,
        hasLength(1),
      );
      c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 2);
      final plan = await planRestore(c.read, JournalRole.customer, ref);
      expect(plan.screens, hasLength(1));
      expect(plan.message, isNull);
    });

    test('18، 52: طلب لحساب آخر لا يُفتح، وطلبه يُفتح', () async {
      final c = await open();
      addTearDown(c.dispose);
      Future<String> place(String customer) => orders.place(
        Order(
          id: '',
          customerId: customer,
          stationId: _a.id,
          stationName: _a.name,
          items: const [],
          deliveryFee: 0,
          status: OrderStatus.onTheWay,
          addressLabel: '',
          addressSummary: '',
        ),
      );
      final mine = await place('dev-user');
      final other = await place('someone-else');
      final ok = await planRestore(
        c.read,
        JournalRole.customer,
        ScreenRef(ScreenKind.orderTracking, {'order': mine}),
      );
      expect(ok.screens, hasLength(1));
      final denied = await planRestore(
        c.read,
        JournalRole.customer,
        ScreenRef(ScreenKind.orderTracking, {'order': other}),
      );
      expect(denied.screens, isEmpty);
      expect(denied.message, contains('الطلب غير متاح'));
    });

    test(
      '50، 52: شاشة صاحب محطة لا تُستعاد في دور العميل (ولا العكس)',
      () async {
        final c = await open();
        addTearDown(c.dispose);
        expect(
          (await planRestore(
            c.read,
            JournalRole.customer,
            const ScreenRef(ScreenKind.ownerStationForm),
          )).screens,
          isEmpty,
        );
        expect(
          (await planRestore(
            c.read,
            JournalRole.owner,
            ScreenRef(ScreenKind.station, {'station': _a.id}),
          )).screens,
          isEmpty,
        );
      },
    );

    test('52: الشاشة المحفوظة لا تنتقل لحساب آخر', () async {
      final store = LocalStore(prefs);
      await store.write(
        'customer-a',
        StoreNamespace.lastScreen,
        'customer',
        ScreenRef(ScreenKind.station, {'station': _a.id}).toJson(),
      );
      final c = await open(); // الحساب الحالي dev-user
      addTearDown(c.dispose);
      expect(
        c.read(screenJournalProvider.notifier).saved(JournalRole.customer),
        isNull,
      );
    });
  });

  group('مسودة إتمام الطلب', () {
    test('25-27: الملاحظة والطابق والدفع تُحفظ وتعود كما هي', () {
      const d = CheckoutDraft(
        floorDelivery: true,
        floorNumber: '3',
        note: 'اتصل قبل الوصول',
        payment: PaymentMethod.pos,
        addressId: 'a1',
        acceptedDeliveryFee: 0.5,
      );
      final back = CheckoutDraft.fromJson(d.toJson());
      expect(back.floorDelivery, isTrue);
      expect(back.floorNumber, '3');
      expect(back.note, 'اتصل قبل الوصول');
      expect(back.payment, PaymentMethod.pos);
      expect(back.acceptedDeliveryFee, 0.5);
      expect(const CheckoutDraft().isEmpty, isTrue);
      // قيمة غريبة في التخزين لا تكسر الشاشة.
      expect(
        CheckoutDraft.fromJson({'payment': 'bitcoin', 'note': 5}).payment,
        PaymentMethod.cash,
      );
    });

    test(
      '28، 41: نجاح الطلب يمسح مسودته وحدها، لا مسودات المحطات الأخرى',
      () async {
        final c = await open();
        addTearDown(c.dispose);
        final store = c.read(localStoreProvider);
        await store.write(
          'dev-user',
          StoreNamespace.checkoutDraft,
          _a.id,
          const CheckoutDraft(note: 'A').toJson(),
        );
        await store.write(
          'dev-user',
          StoreNamespace.checkoutDraft,
          _b.id,
          const CheckoutDraft(note: 'B').toJson(),
        );
        c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 2);
        c.read(cartProvider(_b.id).notifier).setQuantity(_b1, 1);

        final order = await c
            .read(placeOrderProvider.notifier)
            .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);
        expect(order, isNotNull, reason: '${c.read(placeOrderProvider).error}');
        expect(
          store.read('dev-user', StoreNamespace.checkoutDraft, _a.id),
          isNull,
        );
        expect(
          store.read('dev-user', StoreNamespace.checkoutDraft, _b.id),
          isNotNull,
        );
        expect(c.read(cartProvider(_b.id)), hasLength(1));
      },
    );

    test('مسودة الرسالة تُحفظ تدريجياً وتعود، وتُمسح بعد الإرسال', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final store = LocalStore(prefs);
      final c1 = TextEditingController();
      final b1 = TextDraftBinding.attach(
        controller: c1,
        store: store,
        uid: 'u1',
        namespace: StoreNamespace.chatDraft,
        id: 'orders/o1/messages',
      );
      c1.text = 'وين صرت؟';
      await Future<void>.delayed(const Duration(milliseconds: 450));
      b1.dispose();

      final c2 = TextEditingController();
      final b2 = TextDraftBinding.attach(
        controller: c2,
        store: store,
        uid: 'u1',
        namespace: StoreNamespace.chatDraft,
        id: 'orders/o1/messages',
      );
      expect(c2.text, 'وين صرت؟');
      expect(b2.restored, isTrue);
      // حساب آخر لا يرى المسودة.
      final c3 = TextEditingController();
      TextDraftBinding.attach(
        controller: c3,
        store: store,
        uid: 'u2',
        namespace: StoreNamespace.chatDraft,
        id: 'orders/o1/messages',
      ).dispose();
      expect(c3.text, isEmpty);

      c2.clear(); // الإرسال يفرّغ الحقل
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(
        store.read('u1', StoreNamespace.chatDraft, 'orders/o1/messages'),
        isNull,
      );
      b2.dispose();
    });

    test('بصمة الأصل تكشف تغيّره أثناء الانقطاع (48)', () {
      final before = fingerprintOf({'price': 2.5, 'name': 'x'});
      expect(
        fingerprintOf({'name': 'x', 'price': 2.5}),
        before,
        reason: 'الترتيب لا يهم',
      );
      expect(fingerprintOf({'name': 'x', 'price': 3.0}), isNot(before));
    });
  });

  group('طلب انقطع ردّه', () {
    test(
      '38-43: وصل الطلب ثم أُغلق التطبيق: عند الفتح نطابقه دون إعادة إرسال',
      () async {
        final lost = _LostReply();
        orders = lost;
        final c1 = await open();
        c1.read(cartProvider(_a.id).notifier).setQuantity(_a1, 2);
        c1.read(cartProvider(_b.id).notifier).setQuantity(_b1, 1);
        c1.read(cartProvider(_c.id).notifier).setQuantity(_c1, 4);
        await c1
            .read(localStoreProvider)
            .write(
              'dev-user',
              StoreNamespace.checkoutDraft,
              _a.id,
              const CheckoutDraft(note: 'x').toJson(),
            );
        expect(
          await c1
              .read(placeOrderProvider.notifier)
              .submit(station: _a, address: _address, expectedDeliveryFee: 0.5),
          isNull,
        );
        c1.dispose();

        final c2 = await open();
        addTearDown(c2.dispose);
        final done = await reconcilePendingCheckouts(c2.read, 'dev-user');

        expect(done, hasLength(1));
        expect(done.single.stationId, _a.id);
        expect(lost.calls, 1, reason: 'لا إعادة إرسال');
        expect(lost.ids, hasLength(1), reason: 'لا طلب مكرر');
        expect(c2.read(cartProvider(_a.id)), isEmpty);
        expect(c2.read(cartProvider(_b.id)), hasLength(1), reason: '43');
        expect(c2.read(cartProvider(_c.id)).single.quantity, 4, reason: '43');
        expect(
          c2
              .read(localStoreProvider)
              .read('dev-user', StoreNamespace.checkoutDraft, _a.id),
          isNull,
        );
        // مرة ثانية: لا شيء معلّق.
        expect(await reconcilePendingCheckouts(c2.read, 'dev-user'), isEmpty);
      },
    );

    test(
      'لم يصل الطلب: السلة والمحاولة تبقيان، وإعادة الضغط بنفس المعرّف',
      () async {
        orders = _NeverReaches();
        final c1 = await open();
        c1.read(cartProvider(_a.id).notifier).setQuantity(_a1, 2);
        await c1
            .read(placeOrderProvider.notifier)
            .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);
        final first = CheckoutAttempts.withPrefs(prefs).load('dev-user', _a.id);
        expect(first, isNotNull);
        c1.dispose();

        final c2 = await open();
        addTearDown(c2.dispose);
        expect(await reconcilePendingCheckouts(c2.read, 'dev-user'), isEmpty);
        expect(c2.read(cartProvider(_a.id)).single.quantity, 2);
        expect(
          CheckoutAttempts.withPrefs(prefs).load('dev-user', _a.id)!.id,
          first!.id,
        );
      },
    );

    test('57: محاولات حساب آخر لا تُطابق ولا تُمسح', () async {
      CheckoutAttempts.withPrefs(prefs).save(
        'other',
        _a.id,
        const CheckoutAttempt(
          key: 'k',
          id: 'o1',
          number: '1',
          items: {'p1': 1},
        ),
      );
      final c = await open();
      addTearDown(c.dispose);
      expect(await reconcilePendingCheckouts(c.read, 'dev-user'), isEmpty);
      expect(CheckoutAttempts.withPrefs(prefs).load('other', _a.id), isNotNull);
    });
  });

  group('مسح البيانات وعزل الحسابات', () {
    test(
      'مسح البيانات المحفوظة: ينسى البريد والمسودات، ويُبقي السلال والمحاولات',
      () async {
        final c = await open();
        addTearDown(c.dispose);
        await RememberMe(
          prefs,
        ).onSignedIn(uid: 'dev-user', email: 'a@x.com', remember: true);
        final store = c.read(localStoreProvider);
        await store.write('dev-user', StoreNamespace.productDraft, 'new', {
          'n': 1,
        });
        c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 1);
        CheckoutAttempts.withPrefs(prefs).save(
          'dev-user',
          _b.id,
          const CheckoutAttempt(key: 'k', id: 'o9', number: '9', items: {}),
        );

        await clearSavedDeviceData(c.read);

        expect(RememberMe(prefs).rememberedEmail, isEmpty);
        expect(store.idsIn('dev-user', StoreNamespace.productDraft), isEmpty);
        expect(c.read(cartProvider(_a.id)), hasLength(1));
        expect(
          CheckoutAttempts.withPrefs(prefs).load('dev-user', _b.id),
          isNotNull,
        );
      },
    );

    test('حساب محذوف: لا يبقى منه شيء على الجهاز', () async {
      final c = await open();
      addTearDown(c.dispose);
      c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 1);
      await c.read(localStoreProvider).write(
        'dev-user',
        StoreNamespace.addressDraft,
        'new',
        {'street': 'x'},
      );
      await wipeDeviceDataForDeletedAccount(c.read, 'dev-user');
      expect(prefs.getKeys().where((k) => k.contains('dev-user')), isEmpty);
    });
  });
}
