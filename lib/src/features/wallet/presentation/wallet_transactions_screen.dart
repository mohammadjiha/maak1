import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/paging/fetch_limit.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/skeletons.dart';
import '../application/wallet_providers.dart';
import '../domain/wallet_transaction.dart';

/// سجل عمليات المحفظة — من Firebase لحظياً.
class WalletTransactionsScreen extends ConsumerWidget {
  const WalletTransactionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txAsync = ref.watch(walletTransactionsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('سجل العمليات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
      ),
      // نبقي آخر صفحة ظاهرة أثناء جلب الدفعة التالية فلا تومض القائمة.
      body: switch (txAsync) {
        AsyncValue(:final value?) => PagedList<WalletTransaction>(
            items: value.items,
            idOf: (t) => t.id,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            spacing: 10,
            empty: const _Empty(),
            hasMore: value.hasMore,
            onLoadMore: () =>
                ref.read(fetchLimitProvider(kWalletTxLimitKey).notifier).more(),
            onRefresh: () async => ref.invalidate(walletTransactionsProvider),
            itemBuilder: (_, tx) => _TxTile(tx: tx),
          ),
        AsyncValue(:final error?) => AppErrorView(
            error: error,
            title: 'تعذّر تحميل السجل',
            onRetry: () => ref.invalidate(walletTransactionsProvider),
          ),
        _ => const SkeletonList(count: 4),
      },
    );
  }
}

class _TxTile extends StatelessWidget {
  const _TxTile({required this.tx});
  final WalletTransaction tx;

  String _date(DateTime? d) {
    if (d == null) return '';
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}/${two(l.month)}/${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final credit = tx.type.isCredit;
    final color = credit ? AppColors.successInk : AppColors.danger;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(credit ? Icons.add : Icons.remove, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(tx.type.label,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.navy)),
                Text(_date(tx.createdAt),
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text('${credit ? '+' : '-'}${tx.amount.toStringAsFixed(2)} د.أ',
              style: TextStyle(
                  color: color, fontWeight: FontWeight.bold, fontSize: 15)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history, size: 56, color: AppColors.textSecondary),
          SizedBox(height: 12),
          Text('لا توجد عمليات بعد',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
