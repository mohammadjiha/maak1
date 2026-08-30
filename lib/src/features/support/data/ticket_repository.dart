import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/ticket.dart';

/// مستودع تذاكر الدعم على Firestore.
class TicketRepository {
  TicketRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('tickets');

  Future<String> create(Ticket t) async {
    final ref = await _col.add(t.toCreateMap());
    return ref.id;
  }

  Stream<List<Ticket>> watchForCustomer(String customerId) => _col
      .where('customerId', isEqualTo: customerId)
      .snapshots()
      .map(_mapDocs);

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

  Future<void> addMessage(String ticketId, TicketMessage m,
      {TicketStatus? newStatus}) async {
    final batch = _db.batch();
    batch.set(_col.doc(ticketId).collection('messages').doc(), m.toMap());
    batch.set(
        _col.doc(ticketId),
        {
          'updatedAt': FieldValue.serverTimestamp(),
          if (newStatus != null) 'status': newStatus.name,
        },
        SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> setStatus(String ticketId, TicketStatus status) =>
      _col.doc(ticketId).set(
          {'status': status.name, 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true));

  List<Ticket> _mapDocs(QuerySnapshot<Map<String, dynamic>> s) {
    final list = s.docs.map((d) => Ticket.fromMap(d.id, d.data())).toList();
    // ترتيب من الأحدث للأقدم محلياً (تفادي الحاجة لفهرس مركّب).
    list.sort((a, b) => (b.createdAt ?? DateTime(0))
        .compareTo(a.createdAt ?? DateTime(0)));
    return list;
  }
}
