import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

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
    final body = readAs<String>(m['body']) ?? '';
    return Ticket(
      id: id,
      number: readAs<String>(m['number']) ??
          (id.length > 4 ? id.substring(0, 4) : id).toUpperCase(),
      customerId: readAs<String>(m['customerId']) ?? '',
      customerName: readAs<String>(m['customerName']) ?? 'عميل',
      customerPhone: readAs<String>(m['customerPhone']) ?? '',
      stationId: readAs<String>(m['stationId']) ?? '',
      stationName: readAs<String>(m['stationName']) ?? '',
      ownerId: readAs<String>(m['ownerId']) ?? '',
      department: readAs<String>(m['department']) ?? 'أخرى',
      subject: readAs<String>(m['subject']) ?? '',
      body: body,
      priority: TicketPriority.from(readAs<String>(m['priority'])),
      status: TicketStatus.from(readAs<String>(m['status'])),
      orderId: readAs<String>(m['orderId']) ?? '',
      createdAt: _time(m['createdAt']),
      requesterType: readAs<String>(m['requesterType']) ?? 'customer',
      lastMessage: readAs<String>(m['lastMessage']) ?? body,
      lastSenderRole: TicketRole.from(readAs<String>(m['lastSenderRole'])),
      lastMessageAt: _time(m['lastMessageAt']),
      customerUnread: readAs<bool>(m['customerUnread']) ?? false,
      // تذاكر قديمة بلا الحقل: المفتوحة تعتبر بانتظار الدعم.
      supportUnread: readAs<bool>(m['supportUnread']) ??
          (TicketStatus.from(readAs<String>(m['status'])) == TicketStatus.open),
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
    final name = readAs<String>(m['senderName']) ?? '';
    final rawRole = readAs<String>(m['role']);
    return TicketMessage(
      senderId: readAs<String>(m['senderId']) ?? '',
      senderName: name,
      body: readAs<String>(m['body']) ?? '',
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
