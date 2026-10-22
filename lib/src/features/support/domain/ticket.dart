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

/// من كتب آخر رسالة في التذكرة.
enum TicketRole {
  customer,
  owner,
  support;

  static TicketRole from(String? v) => TicketRole.values
      .firstWhere((e) => e.name == v, orElse: () => TicketRole.customer);
}

DateTime? _time(Object? v) => v is Timestamp ? v.toDate() : null;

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
    this.requesterType = 'customer',
    this.lastMessage = '',
    this.lastSenderRole = TicketRole.customer,
    this.lastMessageAt,
    this.customerUnread = false,
    this.supportUnread = true,
  });

  final String id;
  final String number;

  /// صاحب التذكرة (عميل أو صاحب محطة يراسل الدعم).
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String stationId;
  final String stationName;

  /// صاحب المحطة المعنيّة بالشكوى (إن وُجدت).
  final String ownerId;
  final String department;
  final String subject;
  final String body;
  final TicketPriority priority;
  final TicketStatus status;
  final String orderId;
  final DateTime? createdAt;

  /// نوع حساب صاحب التذكرة: customer أو station_owner.
  final String requesterType;

  /// معاينة آخر رسالة ومن كتبها ومتى — لقائمة التذاكر.
  final String lastMessage;
  final TicketRole lastSenderRole;
  final DateTime? lastMessageAt;

  /// رد جديد لم يقرأه صاحب التذكرة / لم يقرأه الدعم.
  final bool customerUnread;
  final bool supportUnread;

  bool get fromStationOwner => requesterType == 'station_owner';

  /// محادثة مباشرة مع الإدارة (لا شكوى بنموذج).
  bool get isSupportChat => subject == kSupportChatSubject && stationId.isEmpty;

  /// آخر نشاط (لترتيب القوائم).
  DateTime? get activityAt => lastMessageAt ?? createdAt;

  factory Ticket.fromMap(String id, Map<String, dynamic> m) {
    final body = m['body'] as String? ?? '';
    return Ticket(
      id: id,
      number: m['number'] as String? ??
          (id.length > 4 ? id.substring(0, 4) : id).toUpperCase(),
      customerId: m['customerId'] as String? ?? '',
      customerName: m['customerName'] as String? ?? 'عميل',
      customerPhone: m['customerPhone'] as String? ?? '',
      stationId: m['stationId'] as String? ?? '',
      stationName: m['stationName'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      department: m['department'] as String? ?? 'أخرى',
      subject: m['subject'] as String? ?? '',
      body: body,
      priority: TicketPriority.from(m['priority'] as String?),
      status: TicketStatus.from(m['status'] as String?),
      orderId: m['orderId'] as String? ?? '',
      createdAt: _time(m['createdAt']),
      requesterType: m['requesterType'] as String? ?? 'customer',
      lastMessage: m['lastMessage'] as String? ?? body,
      lastSenderRole: TicketRole.from(m['lastSenderRole'] as String?),
      lastMessageAt: _time(m['lastMessageAt']),
      customerUnread: m['customerUnread'] as bool? ?? false,
      // تذاكر قديمة بلا الحقل: المفتوحة تعتبر بانتظار الدعم.
      supportUnread: m['supportUnread'] as bool? ??
          (TicketStatus.from(m['status'] as String?) == TicketStatus.open),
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
        'requesterType': requesterType,
        'lastMessage': body,
        'lastSenderRole': TicketRole.customer.name,
        'customerUnread': false,
        'supportUnread': true,
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessageAt': FieldValue.serverTimestamp(),
      };
}

/// رسالة/رد داخل التذكرة.
@immutable
class TicketMessage {
  const TicketMessage({
    required this.senderId,
    required this.senderName,
    required this.body,
    this.role = TicketRole.customer,
    this.createdAt,
  });

  final String senderId;
  final String senderName;
  final String body;

  /// دور الكاتب: صاحب التذكرة، صاحب المحطة، أو الدعم الفني.
  final TicketRole role;
  final DateTime? createdAt;

  factory TicketMessage.fromMap(Map<String, dynamic> m) {
    final name = m['senderName'] as String? ?? '';
    final rawRole = m['role'] as String?;
    return TicketMessage(
      senderId: m['senderId'] as String? ?? '',
      senderName: name,
      body: m['body'] as String? ?? '',
      // رسائل قديمة بلا دور: ردود الدعم كانت باسم «الدعم الفني».
      role: rawRole != null
          ? TicketRole.from(rawRole)
          : (name == kSupportSenderName
              ? TicketRole.support
              : TicketRole.customer),
      createdAt: _time(m['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'senderId': senderId,
        'senderName': senderName,
        'body': body,
        'role': role.name,
        'createdAt': FieldValue.serverTimestamp(),
      };
}

/// الاسم الظاهر لردود فريق الدعم (السوبر أدمن).
const kSupportSenderName = 'الدعم الفني';

/// موضوع المحادثة المباشرة مع الإدارة (بلا نموذج شكوى).
const kSupportChatSubject = 'محادثة مع الإدارة';
