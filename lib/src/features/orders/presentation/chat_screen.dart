import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/order.dart';

// مزود عالمي للاحتفاظ بالرسائل بحيث يحمل سجل الدردشة لكل طلب
class MockMessagesNotifier extends Notifier<Map<String, List<Map<String, dynamic>>>> {
  static const _defaultMessages = [
    {
      'type': 'system',
      'text': 'خرجت سيارة التوصيل باتجاهك',
      'time': 'اليوم',
      'icon': Icons.local_shipping_outlined,
    },
    {
      'type': 'received_text',
      'text': 'مرحباً محمد، السائق في الطريق إليك الآن.',
      'time': '2:15 PM',
    },
    {
      'type': 'sent_text',
      'text': 'تمام، شكراً لك. هل يمكنه الاتصال عند الوصول؟',
      'time': '2:16 PM',
      'read': true,
    },
    {
      'type': 'received_image',
      'imageUrl': 'https://firebasestorage.googleapis.com/v0/b/maak-b4d24.appspot.com/o/default_station.png?alt=media',
      'caption': 'صورة التحميل من المحطة',
      'time': '2:18 PM',
    },
    {
      'type': 'received_image_map',
      'imageUrl': 'map', 
      'time': '2:20 PM',
    }
  ];

  @override
  Map<String, List<Map<String, dynamic>>> build() {
    return {};
  }

  void addMessage(String orderId, Map<String, dynamic> message) {
    final currentList = state[orderId] ?? _defaultMessages;
    state = {
      ...state,
      orderId: [...currentList, message]
    };
  }
}

final mockMessagesProvider = NotifierProvider<MockMessagesNotifier, Map<String, List<Map<String, dynamic>>>>(MockMessagesNotifier.new);

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    if (_messageController.text.trim().isEmpty) return;
    
    final newMessage = {
      'type': 'sent_text',
      'text': _messageController.text.trim(),
      'time': 'الآن',
      'read': false,
    };

    // إضافة الرسالة للمزود العالمي
    ref.read(mockMessagesProvider.notifier).addMessage(widget.order.id, newMessage);
    
    _messageController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final messagesMap = ref.watch(mockMessagesProvider);
    final messages = messagesMap[widget.order.id] ?? MockMessagesNotifier._defaultMessages;
    final shortId = widget.order.id.length > 5
        ? widget.order.id.substring(widget.order.id.length - 5).toUpperCase()
        : widget.order.id.toUpperCase();
    final displayId = '#MW-$shortId';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        shadowColor: Colors.black12,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'محطة ${widget.order.stationName}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.navy),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.verified, color: AppColors.primary, size: 16),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'متصل الآن',
                  style: TextStyle(color: Colors.green, fontSize: 11),
                ),
                const SizedBox(width: 8),
                Text(
                  '• طلب $displayId',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                ),
              ],
            )
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: InkWell(
              onTap: () async {
                final phone = widget.order.driverPhone;
                if (phone != null && phone.isNotEmpty) {
                  final uri = Uri.parse('tel:$phone');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri);
                  }
                }
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: AppColors.navy,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.call, color: Colors.white, size: 20),
              ),
            ),
          )
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final msg = messages[index];
                
                if (msg['type'] == 'system') {
                  return _buildSystemMessage(msg);
                } else if (msg['type'] == 'received_text') {
                  return _buildReceivedMessage(msg);
                } else if (msg['type'] == 'sent_text') {
                  return _buildSentMessage(msg);
                } else if (msg['type'] == 'received_image' || msg['type'] == 'received_image_map') {
                  return _buildImageMessage(msg);
                }
                
                return const SizedBox.shrink();
              },
            ),
          ),
          
          // حقل الإدخال السفلي
          Container(
            color: Colors.white,
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(context).padding.bottom + 12,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.security, size: 14, color: Colors.red),
                    const SizedBox(width: 4),
                    Text(
                      'تجنب مشاركة معلومات الدفع داخل المحادثة.',
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    InkWell(
                      onTap: () {},
                      child: const Padding(
                        padding: EdgeInsets.all(8.0),
                        child: Icon(Icons.attach_file, color: AppColors.textSecondary),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: TextField(
                          controller: _messageController,
                          decoration: const InputDecoration(
                            hintText: 'اكتب رسالتك...',
                            hintStyle: TextStyle(color: AppColors.dotInactive),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          ),
                          onSubmitted: (_) => _sendMessage(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _sendMessage,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          color: AppColors.navy,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.send, color: Colors.white, size: 20),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSystemMessage(Map<String, dynamic> msg) {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.dotInactive.withOpacity(0.3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(msg['time'], style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 24),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                msg['text'],
                style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(width: 8),
              Icon(msg['icon'], color: AppColors.primaryDark, size: 16),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReceivedMessage(Map<String, dynamic> msg) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 4, left: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.border.withOpacity(0.5),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
              ),
            ),
            child: Text(
              msg['text'],
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              msg['time'],
              style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSentMessage(Map<String, dynamic> msg) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 4, right: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: Text(
              msg['text'],
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.done_all, 
                  size: 14, 
                  color: msg['read'] == true ? AppColors.primary : AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  msg['time'],
                  style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageMessage(Map<String, dynamic> msg) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 4, left: 40),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.border.withOpacity(0.5),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: msg['imageUrl'] == 'map' 
                    ? Container(height: 120, width: 220, color: Colors.grey.shade300, child: const Center(child: Icon(Icons.map, color: Colors.white)))
                    : Image.network(
                        msg['imageUrl'],
                        width: 220,
                        height: 200,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 220,
                          height: 200,
                          color: Colors.grey.shade300,
                          child: const Icon(Icons.image, color: Colors.grey),
                        ),
                      ),
                ),
                if (msg['caption'] != null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Text(
                      msg['caption'],
                      style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              msg['time'],
              style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
