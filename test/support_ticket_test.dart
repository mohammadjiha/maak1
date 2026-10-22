import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/notifications/push_service.dart';
import 'package:maak/src/features/support/domain/ticket.dart';
import 'package:maak/src/features/support/presentation/widgets/support_chat.dart';

void main() {
  group('تذكرة الدعم', () {
    test('تذكرة جديدة تصل للدعم كـ«بانتظار ردّك» ومعها نص الشكوى', () {
      const t = Ticket(
        id: 't1',
        number: 'TK-1',
        customerId: 'c1',
        customerName: 'أحمد',
        customerPhone: '0790000000',
        stationId: '',
        stationName: '',
        ownerId: '',
        department: 'أخرى',
        subject: 'مشكلة بالدفع',
        body: 'انخصم المبلغ مرتين',
        priority: TicketPriority.medium,
        status: TicketStatus.open,
        orderId: '',
      );
      final map = t.toCreateMap();
      expect(map['supportUnread'], isTrue);
      expect(map['customerUnread'], isFalse);
      expect(map['lastMessage'], 'انخصم المبلغ مرتين');
      expect(map['lastSenderRole'], 'customer');
      expect(map['createdAt'], isA<FieldValue>());
    });

    test('تذكرة قديمة بلا حقول جديدة: المفتوحة بانتظار الدعم', () {
      final t = Ticket.fromMap('x', {
        'customerId': 'c1',
        'subject': 's',
        'body': 'نص',
        'status': 'open',
      });
      expect(t.supportUnread, isTrue);
      expect(t.customerUnread, isFalse);
      expect(t.lastMessage, 'نص');

      final waiting = Ticket.fromMap('y', {'status': 'waiting'});
      expect(waiting.supportUnread, isFalse);
    });

    test('آخر نشاط = آخر رسالة إن وُجدت', () {
      final created = DateTime(2026, 10, 1);
      final last = DateTime(2026, 10, 2);
      final t = Ticket.fromMap('x', {
        'createdAt': Timestamp.fromDate(created),
        'lastMessageAt': Timestamp.fromDate(last),
        'lastSenderRole': 'support',
        'customerUnread': true,
      });
      expect(t.activityAt, last);
      expect(t.lastSenderRole, TicketRole.support);
      expect(t.customerUnread, isTrue);
    });
  });

  group('رسائل الدعم', () {
    test('رد الدعم يُحفظ بدوره ويُقرأ كما هو', () {
      const m = TicketMessage(
        senderId: 'admin',
        senderName: kSupportSenderName,
        body: 'تم الحل',
        role: TicketRole.support,
      );
      final map = m.toMap();
      expect(map['role'], 'support');
      expect(map['createdAt'], isA<FieldValue>());
      final back = TicketMessage.fromMap({...map, 'createdAt': null});
      expect(back.role, TicketRole.support);
      expect(back.body, 'تم الحل');
    });

    test('رسائل قديمة بلا دور: «الدعم الفني» تُعرف كدعم', () {
      final support = TicketMessage.fromMap(
          {'senderId': 'a', 'senderName': kSupportSenderName, 'body': 'x'});
      final customer = TicketMessage.fromMap(
          {'senderId': 'c', 'senderName': 'أحمد', 'body': 'y'});
      expect(support.role, TicketRole.support);
      expect(customer.role, TicketRole.customer);
    });

    test('معاينة القائمة تذكر من كتب آخر رسالة', () {
      final t = Ticket.fromMap('x', {
        'lastMessage': 'جرّب مرة ثانية\nلو سمحت',
        'lastSenderRole': 'support',
      });
      expect(supportPreview(t), '$kSupportSenderName: جرّب مرة ثانية لو سمحت');
      expect(
        supportFooterFor(Ticket.fromMap('r', {'status': 'resolved'})),
        isNotNull,
      );
    });
  });

  group('المحادثة المباشرة مع الإدارة', () {
    Ticket ticket({String subject = kSupportChatSubject, String stationId = ''}) =>
        Ticket.fromMap('t1', {
          'customerId': 'c1',
          'subject': subject,
          'stationId': stationId,
          'body': 'مرحبا',
        });

    test('تُعرف بموضوعها وبلا محطة', () {
      expect(ticket().isSupportChat, isTrue);
      expect(ticket(subject: 'مشكلة بالدفع').isSupportChat, isFalse);
      expect(ticket(stationId: 's1').isSupportChat, isFalse);
    });

    test('إشعار رسالة الدعم يحمل معرّف المحادثة لفتحها عند الضغط', () {
      expect(
        PushService.payloadOf(const RemoteMessage(
            data: {'type': 'ticket', 'ticketId': 't1'})),
        'ticket:t1',
      );
      expect(PushService.payloadOf(const RemoteMessage(data: {})), isNull);
    });
  });
}
