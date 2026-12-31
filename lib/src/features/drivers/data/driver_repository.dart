import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/station_driver.dart';
import '../../../core/data/safe_read.dart';

/// مندوبو المحطة ودعواتهم.
abstract class DriverRepository {
  /// كل مندوبي المحطة (لصاحبها).
  Stream<List<StationDriver>> watchDrivers(String stationId);

  /// وثيقة مندوب واحد (لنفسه): null = حُذف من المحطة.
  Stream<StationDriver?> watchDriver(String stationId, String uid);

  /// دعوات المحطة غير المستعملة (لصاحبها).
  Stream<List<DriverInvite>> watchInvites(String stationId);

  /// ينشئ دعوة جديدة ويعيد رمزها.
  Future<String> createInvite(String stationId, String ownerUid);

  Future<void> deleteInvite(String code);

  /// صاحب المحطة يوقف المندوب أو يعيد تفعيله.
  Future<void> setActive(String stationId, String uid, bool active);

  /// صاحب المحطة يحذف المندوب من محطته نهائياً.
  Future<void> remove(String stationId, String uid);

  /// ينضم الحساب [uid] مندوباً بالرمز [code]، ويعيد معرّف المحطة.
  /// كتابة واحدة: الدعوة تُستعمل، وثيقة المندوب تُنشأ، والملف يُربط.
  Future<String> join({
    required String code,
    required String uid,
    required String name,
    required String phone,
  });

  /// المندوب يترك العمل مع المحطة فيعود حسابه عادياً.
  Future<void> leave(String stationId, String uid);
}

/// رسالة واضحة لرمز غير صالح.
class InviteException implements Exception {
  const InviteException(this.message);
  final String message;
  @override
  String toString() => message;
}

class FirestoreDriverRepository implements DriverRepository {
  FirestoreDriverRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _drivers(String stationId) =>
      _db.collection('stations').doc(stationId).collection('drivers');

  CollectionReference<Map<String, dynamic>> get _invites =>
      _db.collection('driverInvites');

  @override
  Stream<List<StationDriver>> watchDrivers(String stationId) =>
      _drivers(stationId).snapshots().map((s) {
        final list = s.docs
            .map((d) => StationDriver.fromMap(d.id, d.data()))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        return list;
      });

  @override
  Stream<StationDriver?> watchDriver(String stationId, String uid) =>
      _drivers(stationId).doc(uid).snapshots().map((d) =>
          d.exists ? StationDriver.fromMap(d.id, d.data()!) : null);

  @override
  Stream<List<DriverInvite>> watchInvites(String stationId) => _invites
      .where('stationId', isEqualTo: stationId)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              if ((readAs<String>(d.data()['usedBy']) ?? '').isEmpty)
                DriverInvite.fromMap(d.id, d.data()),
          ]);

  @override
  Future<String> createInvite(String stationId, String ownerUid) async {
    final code = generateInviteCode();
    await _invites.doc(code).set({
      'stationId': stationId,
      'createdBy': ownerUid,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(DateTime.now().add(kInviteTtl)),
      'usedBy': '',
    });
    return code;
  }

  @override
  Future<void> deleteInvite(String code) => _invites.doc(code).delete();

  @override
  Future<void> setActive(String stationId, String uid, bool active) =>
      _drivers(stationId).doc(uid).update({'active': active});

  @override
  Future<void> remove(String stationId, String uid) =>
      _drivers(stationId).doc(uid).delete();

  @override
  Future<String> join({
    required String code,
    required String uid,
    required String name,
    required String phone,
  }) async {
    final ref = _invites.doc(normalizeInviteCode(code));
    final DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await ref.get(const GetOptions(source: Source.server));
    } on FirebaseException {
      throw const InviteException('تعذّر التحقق من الرمز. تأكد من الإنترنت.');
    }
    if (!snap.exists) throw const InviteException('الرمز غير صحيح.');
    final invite = DriverInvite.fromMap(snap.id, snap.data()!);
    if (invite.isUsed) {
      throw const InviteException('هذا الرمز استُعمل من قبل. اطلب رمزاً جديداً.');
    }
    if (invite.isExpired()) {
      throw const InviteException('انتهت صلاحية الرمز. اطلب رمزاً جديداً.');
    }
    final batch = _db.batch()
      ..update(ref, {'usedBy': uid})
      ..set(_drivers(invite.stationId).doc(uid), {
        'name': name,
        'phone': phone,
        'active': true,
        'inviteCode': invite.code,
        'joinedAt': FieldValue.serverTimestamp(),
      })
      ..update(_db.collection('users').doc(uid),
          {'driverStationId': invite.stationId});
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const InviteException('تعذّر الانضمام بهذا الرمز. اطلب رمزاً '
            'جديداً من صاحب المحطة.');
      }
      rethrow;
    }
    return invite.stationId;
  }

  @override
  Future<void> leave(String stationId, String uid) async {
    final batch = _db.batch()
      ..update(_db.collection('users').doc(uid), {'driverStationId': ''})
      ..delete(_drivers(stationId).doc(uid));
    await batch.commit();
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة والاختبارات بدون Firebase.
class DevDriverRepository implements DriverRepository {
  final Map<String, Map<String, StationDriver>> _byStation = {};
  final Map<String, DriverInvite> _invites = {};
  final _changes = StreamController<void>.broadcast();

  /// ربط الملف (يحاكي users/{uid}.driverStationId) لمن يحتاجه في الاختبار.
  final Map<String, String> links = {};

  void _emit() => _changes.add(null);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<List<StationDriver>> watchDrivers(String stationId) => _watch(() =>
      (_byStation[stationId]?.values.toList() ?? <StationDriver>[])
        ..sort((a, b) => a.name.compareTo(b.name)));

  @override
  Stream<StationDriver?> watchDriver(String stationId, String uid) =>
      _watch(() => _byStation[stationId]?[uid]);

  @override
  Stream<List<DriverInvite>> watchInvites(String stationId) => _watch(() => [
        for (final i in _invites.values)
          if (i.stationId == stationId && !i.isUsed) i,
      ]);

  @override
  Future<String> createInvite(String stationId, String ownerUid) async {
    final code = generateInviteCode();
    _invites[code] = DriverInvite(
        code: code,
        stationId: stationId,
        expiresAt: DateTime.now().add(kInviteTtl));
    _emit();
    return code;
  }

  @override
  Future<void> deleteInvite(String code) async {
    _invites.remove(code);
    _emit();
  }

  @override
  Future<void> setActive(String stationId, String uid, bool active) async {
    final d = _byStation[stationId]?[uid];
    if (d == null) return;
    _byStation[stationId]![uid] = d.copyWith(active: active);
    _emit();
  }

  @override
  Future<void> remove(String stationId, String uid) async {
    _byStation[stationId]?.remove(uid);
    _emit();
  }

  @override
  Future<String> join({
    required String code,
    required String uid,
    required String name,
    required String phone,
  }) async {
    final invite = _invites[normalizeInviteCode(code)];
    if (invite == null) throw const InviteException('الرمز غير صحيح.');
    if (invite.isUsed) {
      throw const InviteException('هذا الرمز استُعمل من قبل. اطلب رمزاً جديداً.');
    }
    if (invite.isExpired()) {
      throw const InviteException('انتهت صلاحية الرمز. اطلب رمزاً جديداً.');
    }
    _invites[invite.code] = DriverInvite(
        code: invite.code,
        stationId: invite.stationId,
        expiresAt: invite.expiresAt,
        usedBy: uid);
    (_byStation[invite.stationId] ??= {})[uid] = StationDriver(
        uid: uid, name: name, phone: phone, joinedAt: DateTime.now());
    links[uid] = invite.stationId;
    _emit();
    return invite.stationId;
  }

  @override
  Future<void> leave(String stationId, String uid) async {
    _byStation[stationId]?.remove(uid);
    links.remove(uid);
    _emit();
  }
}
