import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/chat_message.dart';

/// [threadPath] هو مسار مجموعة الرسائل في Firestore، ويحدّد نوع المحادثة:
/// - محادثة طلب:  orders/{orderId}/messages
/// - محادثة محطة: stations/{stationId}/customerChats/{customerId}/messages
abstract class ChatRepository {
  Stream<List<ChatMessage>> watch(String threadPath);

  /// يرسل رسالة. في محادثة محطة يُمرَّر [customerName] (من العميل) ويُحدَّث
  /// ملخّص المحادثة معها في نفس الكتابة، فتظهر في قائمة رسائل المحطة.
  Future<void> send(String threadPath, ChatMessage message,
      {String? customerName});

  /// محادثات عملاء محطة (العامة، غير المرتبطة بطلب)، الأحدث أولاً.
  Stream<List<StationChat>> watchStationChats(String stationId);
}

/// مسار وثيقة ملخّص محادثة المحطة إن كان [threadPath] محادثة محطة، وإلا null.
String? stationChatDocPath(String threadPath) {
  final m = RegExp(r'^(stations/[^/]+/customerChats/[^/]+)/messages$')
      .firstMatch(threadPath);
  return m?.group(1);
}

Map<String, dynamic> _summary(ChatMessage message, String? customerName) => {
      'lastText': message.text,
      'lastRole': message.role.id,
      'lastAt': (message.createdAt ?? DateTime.now().toUtc()).toIso8601String(),
      if (customerName != null && customerName.isNotEmpty)
        'customerName': customerName,
    };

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
  Future<void> send(String threadPath, ChatMessage message,
      {String? customerName}) async {
    final summaryPath = stationChatDocPath(threadPath);
    if (summaryPath == null) {
      await _firestore.collection(threadPath).add(message.toMap());
      return;
    }
    final batch = _firestore.batch()
      ..set(_firestore.collection(threadPath).doc(), message.toMap())
      ..set(_firestore.doc(summaryPath), _summary(message, customerName),
          SetOptions(merge: true));
    await batch.commit();
  }

  @override
  Stream<List<StationChat>> watchStationChats(String stationId) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('customerChats')
        .orderBy('lastAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => StationChat.fromMap(doc.id, doc.data()))
            .toList());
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

  final _summaries = <String, Map<String, Map<String, dynamic>>>{};
  final _summaryControllers = <String, StreamController<List<StationChat>>>{};

  List<StationChat> _chatsOf(String stationId) {
    final list = [
      for (final e in (_summaries[stationId] ?? const {}).entries)
        StationChat.fromMap(e.key, e.value),
    ]..sort((a, b) =>
        (b.lastAt ?? DateTime(0)).compareTo(a.lastAt ?? DateTime(0)));
    return List.unmodifiable(list);
  }

  @override
  Stream<List<StationChat>> watchStationChats(String stationId) async* {
    yield _chatsOf(stationId);
    yield* _summaryControllers
        .putIfAbsent(stationId,
            () => StreamController<List<StationChat>>.broadcast())
        .stream;
  }

  @override
  Future<void> send(String threadPath, ChatMessage message,
      {String? customerName}) async {
    final summaryPath = stationChatDocPath(threadPath);
    if (summaryPath != null) {
      final parts = summaryPath.split('/'); // stations/{s}/customerChats/{c}
      final byCustomer = _summaries.putIfAbsent(parts[1], () => {});
      byCustomer[parts[3]] = {
        ...?byCustomer[parts[3]],
        ..._summary(message, customerName),
      };
      _summaryControllers[parts[1]]?.add(_chatsOf(parts[1]));
    }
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
