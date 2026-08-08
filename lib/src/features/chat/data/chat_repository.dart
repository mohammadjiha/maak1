import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/chat_message.dart';

/// [threadPath] هو مسار مجموعة الرسائل في Firestore، ويحدّد نوع المحادثة:
/// - محادثة طلب:  orders/{orderId}/messages
/// - محادثة محطة: stations/{stationId}/customerChats/{customerId}/messages
abstract class ChatRepository {
  Stream<List<ChatMessage>> watch(String threadPath);
  Future<void> send(String threadPath, ChatMessage message);
}

class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository(this._firestore);

  final FirebaseFirestore _firestore;

  @override
  Stream<List<ChatMessage>> watch(String threadPath) {
    return _firestore
        .collection(threadPath)
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ChatMessage.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> send(String threadPath, ChatMessage message) async {
    await _firestore.collection(threadPath).add(message.toMap());
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevChatRepository implements ChatRepository {
  final _byThread = <String, List<ChatMessage>>{};
  final _controllers = <String, StreamController<List<ChatMessage>>>{};
  var _nextId = 1;

  StreamController<List<ChatMessage>> _controllerFor(String path) =>
      _controllers.putIfAbsent(
        path,
        () => StreamController<List<ChatMessage>>.broadcast(),
      );

  List<ChatMessage> _listFor(String path) =>
      _byThread.putIfAbsent(path, () => <ChatMessage>[]);

  @override
  Stream<List<ChatMessage>> watch(String threadPath) async* {
    yield List.unmodifiable(_listFor(threadPath));
    yield* _controllerFor(threadPath).stream;
  }

  @override
  Future<void> send(String threadPath, ChatMessage message) async {
    final list = _listFor(threadPath);
    list.add(ChatMessage(
      id: 'm${_nextId++}',
      senderId: message.senderId,
      role: message.role,
      text: message.text,
      createdAt: DateTime.now(),
    ));
    _controllerFor(threadPath).add(List.unmodifiable(list));
  }
}
