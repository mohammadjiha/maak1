import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// أولوية التذكرة.
enum TicketPriority {
  low('منخفضة'),
  medium('متوسطة'),
  high('مرتفعة');

  const TicketPriority(this.label);
  final String label;

  static TicketPriority from(String? v) =>
      TicketPriority.values.firstWhere((e) => e.name == v,
          orElse: () => TicketPriority.medium);
}

/// حالة التذكرة خلال دورة حياتها.
enum TicketStatus {
  open('مفتوحة'),
  inProgress('قيد المعالجة'),
  waiting('بانتظار الرد'),
  resolved('تم حلها');

  const TicketStatus(this.label);
  final String label;

  static TicketStatus from(String? v) =>
      TicketStatus.values.firstWhere((e) => e.name == v,
          orElse: () => TicketStatus.open);
}

/// أقسام الشكاوى.
const kTicketDepartments = <String>[
  'أعطال فنية',
  'تأخير توصيل',
  'جودة المياه',
  'مشكلة في الدفع',
  'أخرى',
];

@immutable
class Ticket {
  const Ticket({
    required this.id,
    required this.number,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.stationId,
    required this.stationName,
    required this.ownerId,
    required this.department,
    required this.subject,
    required this.body,
    required this.priority,
    required this.status,
    required this.orderId,
    this.createdAt,
  });

  final String id;
  final String number;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String stationId;
  final String stationName;
  final String ownerId;
  final String department;
  final String subject;
  final String body;
  final TicketPriority priority;
  final TicketStatus status;
  final String orderId;
  final DateTime? createdAt;

  factory Ticket.fromMap(String id, Map<String, dynamic> m) {
    final ts = m['createdAt'];
    return Ticket(
      id: id,
      number: m['number'] as String? ?? id.substring(0, 4).toUpperCase(),
      customerId: m['customerId'] as String? ?? '',
      customerName: m['customerName'] as String? ?? 'عميل',
      customerPhone: m['customerPhone'] as String? ?? '',
      stationId: m['stationId'] as String? ?? '',
      stationName: m['stationName'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      department: m['department'] as String? ?? 'أخرى',
      subject: m['subject'] as String? ?? '',
      body: m['body'] as String? ?? '',
      priority: TicketPriority.from(m['priority'] as String?),
      status: TicketStatus.from(m['status'] as String?),
      orderId: m['orderId'] as String? ?? '',
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }

  Map<String, dynamic> toCreateMap() => {
        'number': number,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'stationId': stationId,
        'stationName': stationName,
        'ownerId': ownerId,
        'department': department,
        'subject': subject,
        'body': body,
        'priority': priority.name,
        'status': status.name,
        'orderId': orderId,
        'createdAt': FieldValue.serverTimestamp(),
      };
}

/// رسالة/رد داخل التذكرة.
@immutable
class TicketMessage {
  const TicketMessage({
    required this.senderId,
    required this.senderName,
    required this.body,
    this.createdAt,
  });

  final String senderId;
  final String senderName;
  final String body;
  final DateTime? createdAt;

  factory TicketMessage.fromMap(Map<String, dynamic> m) {
    final ts = m['createdAt'];
    return TicketMessage(
      senderId: m['senderId'] as String? ?? '',
      senderName: m['senderName'] as String? ?? '',
      body: m['body'] as String? ?? '',
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'senderId': senderId,
        'senderName': senderName,
        'body': body,
        'createdAt': FieldValue.serverTimestamp(),
      };
}
