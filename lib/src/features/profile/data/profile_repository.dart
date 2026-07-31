import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../domain/user_profile.dart';

abstract class ProfileRepository {
  /// يتابع ملف المستخدم؛ يُصدر null إذا لم يُنشأ بعد.
  Stream<UserProfile?> watch(String uid);

  Future<UserProfile?> fetch(String uid);

  Future<void> save(UserProfile profile);
}

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _firestore.collection('users').doc(uid);

  @override
  Stream<UserProfile?> watch(String uid) {
    return _doc(uid).snapshots().map(
          (snapshot) => snapshot.exists
              ? UserProfile.fromMap(uid, snapshot.data()!)
              : null,
        );
  }

  @override
  Future<UserProfile?> fetch(String uid) async {
    final snapshot = await _doc(uid).get();
    if (!snapshot.exists) return null;
    return UserProfile.fromMap(uid, snapshot.data()!);
  }

  @override
  Future<void> save(UserProfile profile) async {
    // set() يكتمل فور الكتابة على الكاش المحلي حتى بدون إنترنت، فيبدو الحفظ
    // ناجحاً بينما لم تصل البيانات للخادم. ننتظر إقرار الخادم صراحةً.
    await _doc(profile.uid).set(profile.toMap(), SetOptions(merge: true));

    try {
      await _firestore.waitForPendingWrites().timeout(
            const Duration(seconds: 15),
          );
    } on TimeoutException {
      throw Exception(
        'تعذّر حفظ بياناتك على الخادم. تحقّق من اتصالك وأعد المحاولة.',
      );
    }
  }
}

/// نسخة تطوير في الذاكرة، لتشغيل الواجهات بدون Firebase.
class DevProfileRepository implements ProfileRepository {
  final _profiles = <String, UserProfile>{};
  final _controller = StreamController<UserProfile?>.broadcast();

  @override
  Stream<UserProfile?> watch(String uid) async* {
    yield _profiles[uid];
    yield* _controller.stream;
  }

  @override
  Future<UserProfile?> fetch(String uid) async => _profiles[uid];

  @override
  Future<void> save(UserProfile profile) async {
    _profiles[profile.uid] = profile;
    debugPrint('حفظ الملف الشخصي (وضع التطوير): ${profile.toMap()}');
    _controller.add(profile);
  }
}
