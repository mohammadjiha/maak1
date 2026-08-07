import 'package:flutter/foundation.dart';

/// دور مُرسل الرسالة.
enum ChatRole {
  customer('customer'),
  owner('owner');

  const ChatRole(this.id);
  final String id;

  static ChatRole fromId(String? id) =>
      values.firstWhere((r) => r.id == id, orElse: () => ChatRole.customer);
}

/// رسالة واحدة داخل محادثة طلب.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.role,
    required this.text,
    this.createdAt,
  });

  final String id;
  final String senderId;
  final ChatRole role;
  final String text;
  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
        'senderId': senderId,
        'role': role.id,
        'text': text,
        'createdAt': (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
      };

  factory ChatMessage.fromMap(String id, Map<String, dynamic> map) =>
      ChatMessage(
        id: id,
        senderId: map['senderId'] as String? ?? '',
        role: ChatRole.fromId(map['role'] as String?),
        text: map['text'] as String? ?? '',
        createdAt: DateTime.tryParse(map['createdAt'] as String? ?? ''),
      );
}
