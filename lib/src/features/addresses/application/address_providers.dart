import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/address_repository.dart';
import '../domain/address.dart';

final addressRepositoryProvider = Provider<AddressRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreAddressRepository(FirebaseFirestore.instance);
  }
  return DevAddressRepository();
});

/// عناوين المستخدم الحالي، الافتراضي أولاً.
final addressesProvider = StreamProvider<List<Address>>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(const []);

  return ref.watch(addressRepositoryProvider).watch(uid).map((addresses) {
    final sorted = [...addresses];
    sorted.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.label.compareTo(b.label);
    });
    return sorted;
  });
});

/// عنوان التوصيل المعتمد: الافتراضي، وإلا أول عنوان، وإلا لا شيء.
final selectedAddressProvider = Provider<Address?>((ref) {
  final addresses = ref.watch(addressesProvider).value ?? const <Address>[];
  if (addresses.isEmpty) return null;
  for (final address in addresses) {
    if (address.isDefault) return address;
  }
  return addresses.first;
});

/// عمليات الحفظ والحذف مع حالة تحميل تعرضها الواجهة.
final addressActionProvider =
    AsyncNotifierProvider<AddressActionController, void>(
  AddressActionController.new,
);

class AddressActionController extends AsyncNotifier<void> {
  @override
  void build() {}

  Future<bool> _run(Future<void> Function(String uid) action) async {
    final uid = ref.read(authRepositoryProvider).currentUserId;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      if (uid == null) throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      await action(uid);
    });
    return !state.hasError;
  }

  Future<bool> save(Address address) => _run((uid) async {
        final repository = ref.read(addressRepositoryProvider);
        if (address.id.isEmpty) {
          await repository.add(uid, address);
        } else {
          await repository.update(uid, address);
          if (address.isDefault) await repository.setDefault(uid, address.id);
        }
      });

  Future<bool> remove(String addressId) => _run(
        (uid) => ref.read(addressRepositoryProvider).remove(uid, addressId),
      );

  Future<bool> setDefault(String addressId) => _run(
        (uid) => ref.read(addressRepositoryProvider).setDefault(uid, addressId),
      );
}
