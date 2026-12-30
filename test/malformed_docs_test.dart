// وثيقة واحدة بنوع حقل خاطئ (من عميل عابث أو نسخة قديمة) لا تُسقط القائمة
// كلها: الحقل الخاطئ يُعامل كغير موجود. القواعد ترفض كتابتها أصلاً
// (tool/rules_test/malformed_docs_test.mjs).
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/data/safe_read.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/chat/domain/chat_message.dart';
import 'package:maak/src/features/drivers/domain/station_driver.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/support/domain/ticket.dart';

const _bad = <Object?>[
  null,
  7,
  1.5,
  double.nan,
  double.infinity,
  true,
  'نص',
  <Object?>[1, 'x', null],
  <String, dynamic>{'lat': 'x', 'status': 3, 'at': 9},
];

/// يضع كل قيمة خاطئة في كل حقل على حدة: لا قراءة منها ترمي استثناءً.
void _fuzz(
  Map<String, dynamic> valid,
  Object? Function(Map<String, dynamic>) parse, {
  List<String> extra = const [],
}) {
  for (final field in {...valid.keys, ...extra}) {
    for (final value in _bad) {
      expect(() => parse({...valid, field: value}), returnsNormally,
          reason: '$field = $value');
    }
  }
}

final _order = <String, dynamic>{
  'orderNumber': 'GH-1',
  'customerId': 'c',
  'customerName': 'عميل',
  'stationId': 's',
  'stationName': 'محطة',
  'items': [
    {'productId': 'p', 'name': 'جالون', 'price': 2.5, 'quantity': 2},
  ],
  'statusHistory': [
    {'status': 'pending', 'at': '2026-12-29T10:00:00.000Z'},
  ],
  'deliveryFee': 0.5,
  'status': 'pending',
  'addressLabel': 'المنزل',
  'addressSummary': 'عمّان',
  'addressPhone': '079',
  'location': {'lat': 31.9, 'lng': 35.9},
  'createdAt': '2026-12-29T10:00:00.000Z',
};

void main() {
  test('طلب بأي حقل خاطئ النوع يُقرأ ولا يرمي', () {
    _fuzz(_order, (m) {
      final o = Order.fromMap('o', m);
      return (o.total, o.itemCount, o.displayNumber, o.finishedAt);
    }, extra: const [
      'addressLandmark', 'floorNumber', 'floorFee', 'floorFeeProductId', //
      'discount', 'note', 'isTest', 'paymentMethod', 'serverCreatedAt',
      'driverName', 'driverPhone', 'driverRating', 'driverLocation',
      'stationLocation', 'cancelReason', 'cancelledBy', 'deliveredBy',
      'driverLocationAt', 'tripStopsBefore', 'driverDeviceId',
      'driverDeviceAt', 'editedAt', 'assignedDriverId', 'commissionRate',
      'commissionAmount',
    ]);
  });

  test('حقل واحد خاطئ لا يغيّر بقية الطلب ولا يخفي جيرانه', () {
    final list = [
      {..._order, 'customerName': 7},
      _order,
    ].map((m) => Order.fromMap('o', m)).toList();
    expect(list, hasLength(2));
    expect(list.first.customerName, '');
    expect(list.first.total, 5.5);
    expect(list.last.customerName, 'عميل');
  });

  test('أصناف وسجل حالات فيها عناصر ليست خرائط: تُتجاهل', () {
    final o = Order.fromMap('o', {
      ..._order,
      'items': [
        3,
        {'productId': 'p', 'name': 8, 'price': 2.0, 'quantity': 3},
      ],
      'statusHistory': ['x', {'status': 'pending', 'at': 5}],
    });
    expect(o.items, hasLength(1));
    expect(o.items.single.name, '');
    expect(o.subtotal, 6);
    expect(o.statusHistory.single.at, isNull);
  });

  test('تقييم وتذكرة ورسائل ومحادثات وملف ومندوب وعنوان', () {
    _fuzz({
      'authorId': 'a', 'authorName': 'x', 'rating': 5, 'comment': '', //
      'orderId': 'o', 'authorPhotoUrl': '', 'createdAt': '',
    }, (m) => Review.fromMap('r', m));
    _fuzz({
      'number': 'T', 'customerId': 'c', 'customerName': 'x', 'body': 'b', //
      'customerPhone': '', 'stationId': '', 'stationName': '', 'ownerId': '',
      'department': '', 'subject': '', 'priority': 'low', 'status': 'open',
      'orderId': '', 'requesterType': 'customer', 'lastMessage': '',
      'lastSenderRole': 'customer', 'customerUnread': false,
      'supportUnread': true, 'createdAt': null, 'lastMessageAt': null,
    }, (m) => Ticket.fromMap('ticket1', m));
    _fuzz({
      'senderId': 'a', 'senderName': 'x', 'body': 'b', 'role': 'customer', //
      'createdAt': null,
    }, TicketMessage.fromMap);
    _fuzz({'senderId': 'a', 'role': 'owner', 'text': 'x', 'createdAt': ''},
        (m) => ChatMessage.fromMap('m', m));
    _fuzz({'customerName': 'x', 'lastText': '', 'lastRole': '', 'lastAt': ''},
        (m) => StationChat.fromMap('c', m));
    _fuzz({'name': 'x', 'phone': '', 'active': true, 'joinedAt': null},
        (m) => StationDriver.fromMap('d', m));
    _fuzz({
      'fullName': 'x', 'email': '', 'phone': '', 'accountType': 'customer', //
      'city': '', 'district': '', 'region': '', 'location': null,
      'stationId': null, 'photoUrl': '', 'blocked': false, 'disabled': false,
      'suspendReason': '', 'createdAt': '', 'driverStationId': '',
    }, (m) => UserProfile.fromMap('u', m));
    _fuzz(<String, dynamic>{'label': 'x', 'city': '', 'phone': ''},
        (m) => Address.fromMap('a', m));
  });

  test('قراءات مساعدة', () {
    expect(readNum(double.nan), isNull);
    expect(readNum(3), 3);
    expect(readAs<String>(5), isNull);
    expect(readMap({1: 'a', 'b': 2}), {'b': 2});
    expect(readMaps('x'), isEmpty);
    expect(readMaps([1, <String, dynamic>{'a': 1}]), [
      {'a': 1},
    ]);
  });
}
