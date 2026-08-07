import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/chat_message.dart';

abstract class ChatRepository {
  /// رسائل طلب واحد، الأقدم أولاً — متابَعة لحظياً.
  Stream<List<ChatMessage>> watch(String orderId);

  Future<void> send(String orderId, ChatMessage message);
}

class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _messages(String orderId) =>
      _firestore.collection('orders').doc(orderId).collection('messages');

  @override
  Stream<List<ChatMessage>> watch(String orderId) {
    // ترتيب بحقل واحد (createdAt) لا يحتاج فهرساً مركّباً.
    return _messages(orderId)
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ChatMessage.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> send(String orderId, ChatMessage message) async {
    await _messages(orderId).add(message.toMap());
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevChatRepository implements ChatRepository {
  final _byOrder = <String, List<ChatMessage>>{};
  final _controllers = <String, StreamController<List<ChatMessage>>>{};
  var _nextId = 1;

  StreamController<List<ChatMessage>> _controllerFor(String orderId) =>
      _controllers.putIfAbsent(
        orderId,
        () => StreamController<List<ChatMessage>>.broadcast(),
      );

  List<ChatMessage> _listFor(String orderId) =>
      _byOrder.putIfAbsent(orderId, () => <ChatMessage>[]);

  @override
  Stream<List<ChatMessage>> watch(String orderId) async* {
    yield List.unmodifiable(_listFor(orderId));
    yield* _controllerFor(orderId).stream;
  }

  @override
  Future<void> send(String orderId, ChatMessage message) async {
    final list = _listFor(orderId);
    list.add(ChatMessage(
      id: 'm${_nextId++}',
      senderId: message.senderId,
      role: message.role,
      text: message.text,
      createdAt: DateTime.now(),
    ));
    _controllerFor(orderId).add(List.unmodifiable(list));
  }
}
