import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/ticket.dart';

/// مستودع تذاكر الدعم على Firestore — يستخدمه العميل وصاحب المحطة والمشرف
/// (نفس الوثائق ونفس الحقول، فتظهر الرسالة فوراً عند الطرف الآخر).
class TicketRepository {
  TicketRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('tickets');

  Future<String> create(Ticket t) async {
    final ref = await _col.add(t.toCreateMap());
    return ref.id;
  }

  /// تذاكر فتحها هذا المستخدم مع الدعم.
  Stream<List<Ticket>> watchForCustomer(String customerId) => _col
      .where('customerId', isEqualTo: customerId)
      .snapshots()
      .map(_mapDocs);

  /// شكاوى العملاء على محطة هذا المالك.
  Stream<List<Ticket>> watchForOwner(String ownerId) => _col
      .where('ownerId', isEqualTo: ownerId)
      .snapshots()
      .map(_mapDocs);

  Stream<Ticket?> watchOne(String id) => _col.doc(id).snapshots().map(
      (d) => d.exists ? Ticket.fromMap(d.id, d.data()!) : null);

  Stream<List<TicketMessage>> watchMessages(String ticketId) => _col
      .doc(ticketId)
      .collection('messages')
      .orderBy('createdAt')
      .snapshots()
      .map((s) => s.docs.map((d) => TicketMessage.fromMap(d.data())).toList());

  /// يضيف رسالة ويحدّث ملخّص التذكرة في كتابة واحدة: آخر رسالة ومن كتبها،
  /// علامات «رد جديد» للطرف الآخر، والحالة.
  ///
  /// - صاحب التذكرة يرد ← تعود «مفتوحة» (حتى لو كانت محلولة) وتنبّه الدعم.
  /// - الدعم يرد ← «بانتظار ردك» وتنبّه صاحب التذكرة.
  /// - صاحب المحطة يرد على شكوى ← تنبّه صاحب التذكرة.
  Future<void> addMessage(
    String ticketId,
    TicketMessage m, {
    TicketStatus? newStatus,
  }) async {
    final status = newStatus ??
        switch (m.role) {
          TicketRole.customer => TicketStatus.open,
          TicketRole.support => TicketStatus.waiting,
          TicketRole.owner => null,
        };
    final batch = _db.batch();
    batch.set(_col.doc(ticketId).collection('messages').doc(), m.toMap());
    batch.set(
        _col.doc(ticketId),
        {
          'lastMessage': m.body,
          'lastSenderRole': m.role.name,
          'lastMessageAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          if (m.role == TicketRole.customer) ...{
            'supportUnread': true,
            'customerUnread': false,
          } else ...{
            'customerUnread': true,
          },
          if (m.role == TicketRole.support) 'supportUnread': false,
          'status': ?status?.name,
        },
        SetOptions(merge: true));
    await batch.commit();
  }

  /// صاحب التذكرة فتح المحادثة: لا ردود جديدة عنده.
  Future<void> markReadByCustomer(String ticketId) =>
      _col.doc(ticketId).set({'customerUnread': false}, SetOptions(merge: true));

  /// الدعم فتح المحادثة.
  Future<void> markReadBySupport(String ticketId) =>
      _col.doc(ticketId).set({'supportUnread': false}, SetOptions(merge: true));

  Future<void> setStatus(String ticketId, TicketStatus status) =>
      _col.doc(ticketId).set(
          {'status': status.name, 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true));

  List<Ticket> _mapDocs(QuerySnapshot<Map<String, dynamic>> s) {
    final list = s.docs.map((d) => Ticket.fromMap(d.id, d.data())).toList();
    // الأحدث نشاطاً أولاً، محلياً (تفادي الحاجة لفهرس مركّب).
    list.sort((a, b) => (b.activityAt ?? DateTime(0))
        .compareTo(a.activityAt ?? DateTime(0)));
    return list;
  }
}
