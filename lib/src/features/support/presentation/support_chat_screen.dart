import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/ticket_providers.dart';
import 'support_screen.dart';
import 'widgets/support_chat.dart';
import '../../../core/persistence/draft_autosaver.dart';
import '../../../core/persistence/local_store.dart';
import '../../../features/auth/application/auth_providers.dart';

/// محادثة مباشرة مع الإدارة (السوبر أدمن) بلا نموذج شكوى: يفتح المستخدم
/// محادثته المستمرة إن وُجدت، وإلا تبدأ أول رسالة يكتبها محادثة جديدة.
/// عند الإدارة تظهر في «تذاكر الدعم» مثل أي تذكرة، والرد لحظي بالاتجاهين.
class SupportChatScreen extends ConsumerStatefulWidget {
  const SupportChatScreen({super.key});

  @override
  ConsumerState<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends ConsumerState<SupportChatScreen> {
  late final TextDraftBinding _draft;

  @override
  void initState() {
    super.initState();
    // ما كُتب ولم يُرسل يبقى بعد الخروج من الشاشة أو إغلاق التطبيق.
    _draft = TextDraftBinding.attach(
      controller: _reply,
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: StoreNamespace.chatDraft,
      id: 'support-start',
    );
  }

  final _reply = TextEditingController();

  @override
  void dispose() {
    _draft.dispose();
    _reply.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    final id = await ref
        .read(createTicketProvider.notifier)
        .startSupportChat(text);
    if (!mounted) return;
    if (id == null) {
      showAppSnack(
        context,
        'ما وصلت الرسالة، تأكد من الإنترنت وجرّب مرة ثانية.',
        type: SnackType.error,
      );
      return;
    }
    _reply.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tickets = ref.watch(myTicketsProvider);
    final chat = ref.watch(supportChatTicketProvider);
    // محادثة قائمة: نفس شاشة التذكرة (رسائل لحظية + قراءة + حالة).
    if (chat != null) return TicketDetailScreen(ticketId: chat.id);

    final sending = ref.watch(createTicketProvider).isLoading;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('الدعم الفني')),
      body: tickets.isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                const Expanded(child: _ChatIntro()),
                SupportReplyBar(
                  controller: _reply,
                  sending: sending,
                  onSend: _start,
                  hint: 'اكتب رسالتك للإدارة…',
                ),
              ],
            ),
    );
  }
}

class _ChatIntro extends StatelessWidget {
  const _ChatIntro();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.water50,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.support_agent_rounded,
                size: 38,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'راسل إدارة غيث',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 6),
            const Text(
              'اكتب سؤالك أو مشكلتك وفريق الدعم بيرد عليك هون مباشرة، '
              'وبيوصلك إشعار مع كل رد.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
