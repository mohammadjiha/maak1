import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../domain/station.dart';
import 'station_providers.dart';

/// ينشئ محطة حقيقية في Firestore مملوكة للمستخدم الحالي (معرّف المحطة = uid)،
/// مع منتجات افتراضية، ويربطها بملفه، فتظهر مباشرة لكل العملاء.
final createStationProvider =
    AsyncNotifierProvider<CreateStationController, void>(
  CreateStationController.new,
);

/// محطة صاحب الحساب الحالي، متابَعة لحظياً (لتعبئة نموذج بيانات المحطة).
final myStationProvider = StreamProvider<Station?>((ref) {
  final stationId = ref.watch(ownerStationIdProvider);
  if (stationId == null) return Stream.value(null);
  return ref.watch(stationRepositoryProvider).watchOne(stationId);
});

/// يحفظ بيانات المحطة التي تظهر للعميل.
final saveStationInfoProvider =
    AsyncNotifierProvider<SaveStationInfoController, void>(
  SaveStationInfoController.new,
);

class SaveStationInfoController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> save(Station station) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      await ref.read(stationRepositoryProvider).saveStation(station);
    });
    state = result;
    return !result.hasError;
  }
}

class CreateStationController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> create() async {
    if (state.isLoading) return false;
    state = const AsyncValue.loading();

    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (uid == null) {
        throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      }

      // في وضع التطوير المحطة التجريبية جاهزة مسبقاً (naqaa).
      if (!ref.read(firebaseReadyProvider)) return;

      final profile = ref.read(currentProfileProvider).value;
      final firestore = FirebaseFirestore.instance;
      final stationRef = firestore.collection('stations').doc(uid);

      // المحطة موجودة على الخادم (ظهرت الشاشة من كاش قديم، أو ضغطة مكررة،
      // أو جهاز آخر): لا نكتب فوق بياناتها ولا نضيف منتجات مكررة، نربطها فقط.
      final existing =
          await stationRef.get(const GetOptions(source: Source.server));
      if (existing.exists) {
        await firestore
            .collection('users')
            .doc(uid)
            .set({'stationId': uid}, SetOptions(merge: true));
        return;
      }

      await stationRef.set({
        'name': profile == null || profile.fullName.isEmpty
            ? 'محطتي'
            : 'محطة ${profile.fullName}',
        'ownerId': uid,
        // نفس أسماء القوائم التي اختارها صاحب المحطة عند التسجيل.
        'city': profile?.city ?? '',
        'district': profile?.district ?? '',
        'region': profile?.region ?? '',
        'address': '',
        // نبدأ من موقع تسجيل صاحب المحطة (GPS الـ onboarding) كنقطة انطلاق،
        // ويقدر يضبطه بدقّة لاحقاً من الخريطة في نموذج بيانات المحطة.
        'location': {
          'lat': profile?.latitude ?? 0,
          'lng': profile?.longitude ?? 0,
        },
        'rating': 0,
        'ratingCount': 0,
        'deliveryFee': 0,
        'minOrderGallons': 1,
        'etaMinFrom': 30,
        'etaMinTo': 45,
        'isOpen': true,
        'isVerified': false,
        'phone': profile?.phone ?? '',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      }, SetOptions(merge: true));

      // منتجات افتراضية يمكن لصاحب المحطة تعديلها لاحقاً.
      const products = [
        {
          'name': 'جالون مياه 18 لتر',
          'description': 'مياه معدنية معبّأة',
          'price': 1.5,
          'category': 'gallon',
          'isAvailable': true,
        },
        {
          'name': 'مياه 600 مل (كرتونة)',
          'description': 'عبوة مناسبة للمناسبات',
          'price': 3.0,
          'category': 'pack',
          'isAvailable': true,
        },
        {
          'name': 'مياه 330 مل (كرتونة)',
          'description': 'عبوة صغيرة',
          'price': 2.5,
          'category': 'pack',
          'isAvailable': true,
        },
      ];

      final productsCol = stationRef.collection('products');
      final batch = firestore.batch();
      for (final product in products) {
        batch.set(productsCol.doc(), product);
      }
      await batch.commit();

      // اربط المحطة بملف المالك (يجعل ownerStationIdProvider يلتقطها).
      await firestore
          .collection('users')
          .doc(uid)
          .set({'stationId': uid}, SetOptions(merge: true));
    });

    state = result;
    return !result.hasError;
  }
}
