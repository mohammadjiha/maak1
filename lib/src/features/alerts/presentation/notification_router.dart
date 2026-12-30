import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../admin/application/admin_providers.dart';
import '../../admin/presentation/admin_nav.dart';
import '../../admin/presentation/admin_sections.dart';
import '../../admin/presentation/sections/admin_kyc_screen.dart';
import '../../admin/presentation/sections/admin_support_screen.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../drivers/application/driver_providers.dart';
import '../../orders/presentation/chat_screen.dart';
import '../../orders/presentation/driver_delivery_screen.dart';
import '../../orders/presentation/order_details_screen.dart';
import '../../orders/presentation/owner_order_details_screen.dart';
import '../../reports/application/reports_providers.dart';
import '../../support/presentation/support_screen.dart';

/// يفتح الشاشة التي يخصّها إشعار أو تنبيه ضُغط. الحمولات من
/// PushService.payloadOf والمستمعين المحليين:
/// `ticket:<id>`، `order:<id>`، `orderChat:<id>`،
/// `stationChat:<stationId>:<customerId>:<الاسم>`، `admin:<القسم>:<المعرّف>`.
///
/// الطرف (عميل أو صاحب محطة) يُعرف من الطلب أو المحادثة نفسها، فالإشعار نفسه
/// يفتح الشاشة الصحيحة لكلٍّ منهما. [navigator] يُقرأ بعد الانتظار لأن
/// الإشعار قد يفتح التطبيق وهو مغلق.
Future<void> openNotificationPayload(
  WidgetRef ref,
  String payload,
  NavigatorState? Function() navigator,
) async {
  final sep = payload.indexOf(':');
  if (sep <= 0) return;
  final kind = payload.substring(0, sep);
  final arg = payload.substring(sep + 1);
  if (arg.isEmpty) return;

  final uid = await ref.read(authStateProvider.future);
  if (uid == null) return;

  Widget? screen;
  switch (kind) {
    case 'ticket':
      final isAdmin = await ref.read(isAdminProvider.future);
      screen = isAdmin
          ? AdminTicketDetailScreen(ticketId: arg)
          : TicketDetailScreen(ticketId: arg);
    case 'order':
      final order = await _readOrder(ref, arg);
      if (order == null) return;
      // المندوب المسند: شاشة التوصيل إن كان الطلب معه في الطريق، وإلا تبقى
      // واجهة طلباته (لا شاشة صاحب المحطة بأزرار لا يملكها).
      final asDriver = order.customerId != uid &&
          order.assignedDriverId == uid &&
          ref.read(myDriverStationIdProvider) == order.stationId &&
          ref.read(ownerStationIdProvider) != order.stationId;
      if (asDriver) {
        if (order.status != OrderStatus.onTheWay &&
            order.status != OrderStatus.arrived) {
          return;
        }
        screen = DriverDeliveryScreen(order: order, asDriver: true);
        break;
      }
      screen = order.customerId == uid
          ? OrderDetailsScreen(order: order)
          : OwnerOrderDetailsScreen(order: order);
    case 'orderChat':
      final order = await _readOrder(ref, arg);
      if (order == null) return;
      final mine = order.customerId == uid;
      final driver = !mine &&
          order.assignedDriverId == uid &&
          ref.read(ownerStationIdProvider) != order.stationId;
      screen = ChatScreen(
        threadPath: orderThreadPath(order.id),
        // نفس عناوين المحادثة حين تُفتح من التتبّع أو من تفاصيل الطلب.
        title: mine
            ? customerOrderChatTitle(order)
            : (order.customerName.isEmpty ? 'العميل' : order.customerName),
        role: mine
            ? ChatRole.customer
            : driver
            ? ChatRole.driver
            : ChatRole.owner,
        phone: mine ? order.driverPhone : order.addressPhone,
        // شريط التتبّع وزرّه شاشة العميل: لا يُعرضان للمندوب.
        trackingOrder: driver ? null : order,
      );
    case 'admin':
      // إشعار للمشرفين فقط: لا يفتح شيئاً لحساب آخر على الجهاز.
      if (!await ref.read(isAdminProvider.future)) return;
      final parts = arg.split(':');
      final section = AdminSection.values.asNameMap()[parts[0]];
      if (section == null) return;
      final id = parts.length > 1 ? parts[1] : '';
      screen = section == AdminSection.kyc && id.isNotEmpty
          ? AdminKycReviewScreen(stationId: id)
          : adminSectionScreen(section);
    case 'stationChat':
      final parts = arg.split(':');
      if (parts.length < 2 || parts[0].isEmpty || parts[1].isEmpty) return;
      final mine = parts[1] == uid;
      final name = parts.skip(2).join(':').trim();
      screen = ChatScreen(
        threadPath: stationThreadPath(parts[0], parts[1]),
        title: name.isNotEmpty ? name : (mine ? 'المحطة' : 'عميل'),
        role: mine ? ChatRole.customer : ChatRole.owner,
      );
  }
  if (screen == null) return;
  final target = screen;
  navigator()?.push(MaterialPageRoute(builder: (_) => target));
}

/// الطلب كما هو الآن، أو null إن حُذف أو لم يعد للمستخدم حق قراءته (إشعار
/// قديم لحساب آخر على نفس الجهاز).
Future<Order?> _readOrder(WidgetRef ref, String orderId) async {
  try {
    return await ref
        .read(orderRepositoryProvider)
        .watchOne(orderId)
        .first
        .timeout(const Duration(seconds: 15));
  } catch (error) {
    debugPrint('تعذّر فتح الطلب من الإشعار: $error');
    return null;
  }
}
