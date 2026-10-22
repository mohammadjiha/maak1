import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/chat/application/chat_providers.dart';
import 'package:maak/src/features/chat/data/chat_repository.dart';
import 'package:maak/src/features/chat/domain/chat_message.dart';

void main() {
  test('مسار ملخّص المحادثة لمحادثات المحطات فقط', () {
    expect(stationChatDocPath(stationThreadPath('s1', 'c1')),
        'stations/s1/customerChats/c1');
    expect(stationChatDocPath(orderThreadPath('o1')), isNull);
  });

  test('رسالة العميل تظهر في قائمة رسائل المحطة، وردّ المحطة يحدّثها',
      () async {
    final repo = DevChatRepository();
    final path = stationThreadPath('s1', 'c1');

    await repo.send(
      path,
      const ChatMessage(
          id: '', senderId: 'c1', role: ChatRole.customer, text: 'مرحبا'),
      customerName: 'أحمد',
    );
    var chats = await repo.watchStationChats('s1').first;
    expect(chats.single.customerId, 'c1');
    expect(chats.single.customerName, 'أحمد');
    expect(chats.single.awaitingReply, isTrue);

    await repo.send(
      path,
      const ChatMessage(
          id: '', senderId: 'owner', role: ChatRole.owner, text: 'أهلاً'),
    );
    chats = await repo.watchStationChats('s1').first;
    expect(chats.single.customerName, 'أحمد'); // ردّ المحطة لا يمسح الاسم
    expect(chats.single.lastText, 'أهلاً');
    expect(chats.single.awaitingReply, isFalse);
    expect(await repo.watchStationChats('other').first, isEmpty);
  });
}
