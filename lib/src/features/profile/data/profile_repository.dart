import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../domain/user_profile.dart';

abstract class ProfileRepository {
  /// يتابع ملف المستخدم؛ يُصدر null إذا لم يُنشأ بعد.
  Stream<UserProfile?> watch(String uid);

  Future<UserProfile?> fetch(String uid);

  Future<void> save(UserProfile profile);

  /// ينشئ ملف حساب جديد فقط: إن وُجد ملف على الخادم لا يُكتب فوقه (لا نوع
  /// حسابه ولا بياناته) ويعيد false. يُستخدم في «أكمل بياناتك».
  Future<bool> createIfAbsent(UserProfile profile);

  /// يكتب الرقم المؤكَّد كرقم تواصل إن كان الملف موجوداً ورقمه فارغاً.
  Future<void> fillMissingPhone(String uid, String phone);
}

/// أول قراءة للملف بلا رد من الخادم خلال هذه المدة تُعدّ تعذّر تحميل
/// (شاشة «إعادة المحاولة») بدل شاشة إقلاع بلا نهاية.
const profileFirstLoadTimeout = Duration(seconds: 20);

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _firestore.collection('users').doc(uid);

  @override
  Stream<UserProfile?> watch(String uid) {
    // «لا يوجد ملف» من الكاش وحده لا يُصدَّق: على جهاز جديد أو بدون إنترنت
    // الكاش فارغ، فكان الحساب القائم (عميلاً أو صاحب محطة) يُعامل كحساب
    // جديد وتظهر له «أكمل بياناتك» واختيار نوع الحساب من جديد. ننتظر
    // تأكيد الخادم أن الملف غير موجود فعلاً.
    final snapshots = _doc(uid)
        .snapshots(includeMetadataChanges: true)
        .where((s) => s.exists || !s.metadata.isFromCache)
        .map(
          (snapshot) => snapshot.exists
              ? UserProfile.fromMap(uid, snapshot.data()!)
              : null,
        );
    return firstEventTimeout(snapshots, profileFirstLoadTimeout);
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

  @override
  Future<bool> createIfAbsent(UserProfile profile) async {
    // معاملة تقرأ من الخادم: ضغطتان، أو جهازان، أو ملف موجود لم يصل للكاش،
    // كلها تنتهي بملف واحد لا يُكتب فوقه.
    try {
      return await _firestore.runTransaction((tx) async {
        final current = await tx.get(_doc(profile.uid));
        if (current.exists) return false;
        tx.set(_doc(profile.uid), profile.toMap());
        return true;
      }).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw Exception(
        'تعذّر حفظ بياناتك على الخادم. تحقّق من اتصالك وأعد المحاولة.',
      );
    }
  }

  @override
  Future<void> fillMissingPhone(String uid, String phone) =>
      _firestore.runTransaction((tx) async {
        final current = await tx.get(_doc(uid));
        if (!current.exists) return;
        if ((current.data()!['phone'] as String? ?? '').trim().isNotEmpty) {
          return;
        }
        tx.update(_doc(uid), {'phone': phone});
      }).timeout(const Duration(seconds: 15));
}

/// يمرّر [source] كما هو، لكن إن لم يصل أول حدث خلال [timeout] يُصدر خطأ
/// (الأحداث اللاحقة لا مهلة عليها).
Stream<T> firstEventTimeout<T>(Stream<T> source, Duration timeout) {
  late StreamController<T> controller;
  StreamSubscription<T>? sub;
  Timer? timer;
  controller = StreamController<T>(
    onListen: () {
      timer = Timer(timeout, () {
        controller.addError(TimeoutException(
          'تعذّر تحميل بياناتك. تحقّق من اتصالك بالإنترنت ثم أعد المحاولة.',
          timeout,
        ));
      });
      sub = source.listen(
        (event) {
          timer?.cancel();
          controller.add(event);
        },
        onError: (Object e, StackTrace s) {
          timer?.cancel();
          controller.addError(e, s);
        },
        onDone: controller.close,
      );
    },
    onCancel: () async {
      timer?.cancel();
      await sub?.cancel();
    },
  );
  return controller.stream;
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

  @override
  Future<bool> createIfAbsent(UserProfile profile) async {
    if (_profiles.containsKey(profile.uid)) return false;
    await save(profile);
    return true;
  }

  @override
  Future<void> fillMissingPhone(String uid, String phone) async {
    final p = _profiles[uid];
    if (p == null || p.phone.trim().isNotEmpty) return;
    await save(UserProfile.fromMap(uid, {...p.toMap(), 'phone': phone}));
  }
}
