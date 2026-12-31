import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/notifications/push_service.dart';
import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/app_errors.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../moderation/report_service.dart';
import '../domain/order.dart';
import 'order_tracking_screen.dart';
import '../../../core/persistence/draft_autosaver.dart';
import '../../../core/persistence/local_store.dart';

/// محادثة مربوطة بـ Firestore. تخدم نوعين:
/// - محادثة طلب: يُمرَّر [trackingOrder] فيظهر زر «تتبّع الطلب».
/// - محادثة محطة عامة: بلا طلب.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.threadPath,
    required this.title,
    required this.role,
    this.phone,
    this.trackingOrder,
  });

  final String threadPath;
  final String title;
  final ChatRole role;
  final String? phone;
  final Order? trackingOrder;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  late final TextDraftBinding _draft;
  final _controller = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // رسالة لم تُرسل تبقى بعد الخروج من الشاشة أو إغلاق التطبيق.
    _draft = TextDraftBinding.attach(
      controller: _controller,
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: StoreNamespace.chatDraft,
      id: widget.threadPath,
    );
    // رسائل هذه المحادثة تظهر أمامه: لا إشعار فوقها وهي مفتوحة.
    openChatThread = widget.threadPath;
  }

  @override
  void dispose() {
    _draft.dispose();
    if (openChatThread == widget.threadPath) openChatThread = null;
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    final ok = await ref.read(sendMessageProvider.notifier).send(
          threadPath: widget.threadPath,
          role: widget.role,
          text: text,
        );
    if (!mounted) return;
    if (!ok) {
      // لا نُضيّع ما كتبه: نعيده للحقل ونوضّح السبب.
      if (_controller.text.isEmpty) _controller.text = text;
      showAppSnack(context,
          'لم تُرسل الرسالة. ${friendlyError(ref.read(sendMessageProvider).error)}',
          type: SnackType.error);
      return;
    }
    _scrollToBottom();
  }

  Future<void> _confirmBlock() async {
    final ok = await confirmAction(
      context,
      title: 'حظر هذه المحادثة؟',
      message:
          'لن تظهر هذه المحادثة في قائمتك ولن تستطيع إرسال رسائل فيها. يمكنك '
          'إلغاء الحظر لاحقاً من هنا.',
      confirmLabel: 'حظر',
      cancelLabel: 'تراجع',
      destructive: true,
      icon: Icons.block,
    );
    if (!ok) return;
    await ref
        .read(hiddenItemsControllerProvider.notifier)
        .hide('blocked_threads', widget.threadPath);
    if (!mounted) return;
    showAppSnack(context, 'تم حظر المحادثة', type: SnackType.success);
    Navigator.of(context).pop();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  bool get _isOrderThread => widget.threadPath.startsWith('orders/');

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(authStateProvider).value;
    final messagesAsync = ref.watch(chatMessagesProvider(widget.threadPath));
    final order = widget.trackingOrder;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 1,
        shadowColor: const Color(0x1A0F4C81),
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: Row(
          children: [
            // أيقونة تميّز نوع المحادثة: مندوب توصيل (طلب) أو محطة (عام).
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              child: Icon(
                order != null ? Icons.delivery_dining : Icons.storefront,
                color: AppColors.primary,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            // Expanded + سطر واحد: اسم محطة طويل كان يفيض عن شريط العنوان.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.navy)),
                  Text(
                      order != null
                          ? 'توصيل الطلب ${order.displayNumber}'
                          : widget.role == ChatRole.driver
                          ? 'محادثة الطلب مع العميل والمحطة'
                          : widget.role == ChatRole.owner
                              ? 'محادثة عميل'
                              : 'محادثة المحطة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (order != null)
            IconButton(
              tooltip: 'تتبّع الطلب',
              icon: const Icon(Icons.location_on, color: AppColors.primary),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => OrderTrackingScreen(order: order)),
              ),
            ),
          if (widget.phone != null && widget.phone!.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.call, color: AppColors.primary),
              onPressed: () async {
                final uri = Uri(scheme: 'tel', path: widget.phone);
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
            ),
          // إبلاغ/حظر — متطلّب App Store لمحتوى المستخدمين.
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppColors.navy),
            onSelected: (v) {
              if (v == 'report') {
                showReportSheet(context, ref,
                    type: ReportType.chat,
                    targetId: widget.threadPath,
                    targetName: widget.title);
              } else if (v == 'block') {
                _confirmBlock();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'report',
                  child: Text('الإبلاغ عن المحادثة',
                      textAlign: TextAlign.right)),
              PopupMenuItem(
                  value: 'block',
                  child: Text('حظر ومنع المحادثة',
                      textAlign: TextAlign.right)),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // شريط تتبّع مختصر داخل محادثة الطلب.
          if (order != null) _TrackingBar(order: order),
          Expanded(
            child: messagesAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => AppErrorView(
                error: e,
                title: 'تعذّر تحميل الرسائل',
                onRetry: () =>
                    ref.invalidate(chatMessagesProvider(widget.threadPath)),
              ),
              data: (messages) {
                if (messages.isEmpty) return const _EmptyChat();
                _scrollToBottom();
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (_, i) {
                    final m = messages[i];
                    final mine = m.senderId == uid;
                    // محادثة الطلب بين ثلاثة (العميل والمحطة والمندوب): اسم
                    // المرسل فوق كل فقاعة ليست منّي، ليُعرف من كتبها.
                    return _Bubble(
                      message: m,
                      mine: mine,
                      sender: !mine && _isOrderThread ? m.role.label : null,
                    );
                  },
                );
              },
            ),
          ),
          _inputBar(),
        ],
      ),
    );
  }

  Widget _inputBar() {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 10,
        bottom: MediaQuery.of(context).padding.bottom + 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.security, size: 13, color: AppColors.danger),
              const SizedBox(width: 4),
              Text('تجنّب مشاركة معلومات الدفع داخل المحادثة.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: TextField(
                    controller: _controller,
                    inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'اكتب رسالتك...',
                      border: InputBorder.none,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _send,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                  ),
                  // في RTL أيقونة الإرسال تشير لليسار (اتجاه الإرسال).
                  child: Transform.flip(
                    flipX: true,
                    child:
                        const Icon(Icons.send, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// شريط حالة الطلب داخل محادثة الطلب + اختصار للتتبّع.
class _TrackingBar extends StatelessWidget {
  const _TrackingBar({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.08),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => OrderTrackingScreen(order: order)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.location_on,
                  size: 18, color: AppColors.primaryDark),
              const SizedBox(width: 6),
              const Text('تتبّع الطلب',
                  style: TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
              const Spacer(),
              Text('الحالة: ${order.status.label}',
                  style: const TextStyle(
                      color: AppColors.navy, fontSize: 12)),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_left,
                  size: 18, color: AppColors.primaryDark),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, this.sender});
  final ChatMessage message;
  final bool mine;

  /// اسم دور المرسل (المحطة/المندوب/العميل) في محادثة الطلب، أو null.
  final String? sender;

  @override
  Widget build(BuildContext context) {
    final time = message.createdAt == null
        ? ''
        : '${message.createdAt!.hour.toString().padLeft(2, '0')}:${message.createdAt!.minute.toString().padLeft(2, '0')}';

    return Align(
      alignment:
          mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          if (sender != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 3, left: 4, right: 4),
              child: Text(sender!,
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary)),
            ),
          Container(
            margin: EdgeInsets.only(
                bottom: 4, left: mine ? 0 : 40, right: mine ? 40 : 0),
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color:
                  mine ? AppColors.navy : AppColors.border.withValues(alpha: 0.5),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
            ),
            child: Text(message.text,
                style: TextStyle(
                    color: mine ? Colors.white : AppColors.textPrimary,
                    fontSize: 14)),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 4, right: 4),
            child: Text(time,
                style: const TextStyle(
                    fontSize: 10, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline, size: 48, color: AppColors.textTertiary),
          SizedBox(height: 12),
          Text('ابدأ المحادثة',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('اكتب رسالتك الأولى بالأسفل',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
