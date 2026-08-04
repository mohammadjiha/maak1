import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

/// فهرس أرقام الهواتف المسجّلة.
///
/// قواعد Firestore تمنع قراءة وثائق المستخدمين الآخرين، لذا نحتفظ بمجموعة
/// منفصلة مفتاحها بصمة SHA-256 للرقم. هذا يسمح بالتحقق من رقم **نعرفه**
/// قبل إرسال رسالة، ويمنع سحب قائمة الأرقام لأن القواعد تمنع `list`.
abstract class PhoneIndexRepository {
  Future<bool> isRegistered(String phoneE164);

  Future<void> register({required String phoneE164, required String uid});
}

/// بصمة الرقم — تُستخدم كمعرّف الوثيقة.
String phoneFingerprint(String phoneE164) =>
    sha256.convert(utf8.encode(phoneE164)).toString();

class FirestorePhoneIndexRepository implements PhoneIndexRepository {
  FirestorePhoneIndexRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String phoneE164) =>
      _firestore.collection('phone_index').doc(phoneFingerprint(phoneE164));

  @override
  Future<bool> isRegistered(String phoneE164) async {
    if (phoneE164.isEmpty) return false;
    // مصدر الحقيقة هو الخادم؛ الكاش قد يكون قديماً أو فارغاً.
    final snapshot = await _doc(phoneE164).get(const GetOptions(
      source: Source.server,
    ));
    return snapshot.exists;
  }

  @override
  Future<void> register({
    required String phoneE164,
    required String uid,
  }) async {
    if (phoneE164.isEmpty) return;
    await _doc(phoneE164).set({
      'uid': uid,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
  }
}

/// نسخة تطوير في الذاكرة.
class DevPhoneIndexRepository implements PhoneIndexRepository {
  final _phones = <String>{};

  @override
  Future<bool> isRegistered(String phoneE164) async =>
      _phones.contains(phoneE164);

  @override
  Future<void> register({
    required String phoneE164,
    required String uid,
  }) async {
    if (phoneE164.isNotEmpty) _phones.add(phoneE164);
  }
}
