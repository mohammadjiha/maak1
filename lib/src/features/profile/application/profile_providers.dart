import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreProfileRepository(FirebaseFirestore.instance);
  }
  return DevProfileRepository();
});

/// ملف المستخدم الحالي من Firestore؛ null يعني أن البيانات لم تُستكمل بعد.
final currentProfileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watch(uid);
});
