import 'package:flutter/foundation.dart';

/// دور مُرسل الرسالة.
enum ChatRole {
  customer('customer', 'العميل'),
  owner('owner', 'المحطة'),
  // مندوب التوصيل المسند للطلب (محادثة الطلب فقط).
  driver('driver', 'المندوب');

  const ChatRole(this.id, this.label);
  final String id;

  /// اسم المرسل فوق فقاعته في محادثة الطلب (ثلاثة أطراف).
  final String label;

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

/// ملخّص محادثة عامة بين عميل ومحطة (وثيقة customerChats/{customerId}):
/// يُحدَّث مع كل رسالة كي تجد المحطة محادثات عملائها في قائمة واحدة.
@immutable
class StationChat {
  const StationChat({
    required this.customerId,
    required this.customerName,
    required this.lastText,
    required this.lastRole,
    this.lastAt,
  });

  final String customerId;
  final String customerName;
  final String lastText;
  final ChatRole lastRole;
  final DateTime? lastAt;

  /// آخر رسالة من العميل: تنتظر رد المحطة.
  bool get awaitingReply => lastRole == ChatRole.customer;

  factory StationChat.fromMap(String id, Map<String, dynamic> map) =>
      StationChat(
        customerId: id,
        customerName: map['customerName'] as String? ?? '',
        lastText: map['lastText'] as String? ?? '',
        lastRole: ChatRole.fromId(map['lastRole'] as String?),
        lastAt: DateTime.tryParse(map['lastAt'] as String? ?? ''),
      );
}
