import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../application/address_providers.dart';
import '../domain/address.dart';
import 'address_form_screen.dart';

/// اختيار عنوان التوصيل وإدارته.
class AddressListScreen extends ConsumerWidget {
  const AddressListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addressesAsync = ref.watch(addressesProvider);
    final selected = ref.watch(selectedAddressProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('اختيار العنوان')),
      body: addressesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Error(message: '$error'),
        data: (addresses) => ListView(
          padding: EdgeInsets.fromLTRB(
            context.pagePadding,
            16,
            context.pagePadding,
            24,
          ),
          children: [
            if (addresses.isEmpty)
              const _EmptyState()
            else ...[
              const _SectionTitle('العناوين المحفوظة'),
              SizedBox(height: context.scale(12)),
              for (final address in addresses) ...[
                _AddressCard(
                  address: address,
                  isSelected: address.id == selected?.id,
                  onSelect: () => ref
                      .read(addressActionProvider.notifier)
                      .setDefault(address.id),
                  onEdit: () => _openForm(context, address),
                  onDelete: () => _confirmDelete(context, ref, address),
                ),
                SizedBox(height: context.scale(12)),
              ],
            ],
            SizedBox(height: context.scale(8)),
            OutlinedButton.icon(
              onPressed: () => _openForm(context, null),
              icon: const Icon(Icons.add_location_alt_outlined, size: 18),
              label: const Text('إضافة عنوان جديد'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                side: const BorderSide(color: AppColors.primary),
                foregroundColor: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: selected == null
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: context.pagePadding,
                  vertical: 10,
                ),
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pop(selected),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('تأكيد العنوان'),
                ),
              ),
            ),
    );
  }

  Future<void> _openForm(BuildContext context, Address? address) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddressFormScreen(existing: address),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Address address,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف العنوان؟'),
        content: Text('سيُحذف "${address.label}" نهائياً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('تراجع'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      await ref.read(addressActionProvider.notifier).remove(address.id);
    }
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.address,
    required this.isSelected,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final Address address;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.all(context.scale(14)),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.06)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.6 : 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                  color: isSelected ? AppColors.primary : AppColors.dotInactive,
                ),
                const SizedBox(width: 10),
                Icon(
                  _iconFor(address.label),
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  address.label,
                  style: TextStyle(
                    fontSize: context.scale(15),
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                if (address.isDefault) const _DefaultBadge(),
              ],
            ),
            SizedBox(height: context.scale(8)),
            Text(
              address.summary,
              style: const TextStyle(
                fontSize: 12,
                height: 1.6,
                color: AppColors.textSecondary,
              ),
            ),
            if (address.landmark.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                address.landmark,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            SizedBox(height: context.scale(6)),
            Row(
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('تعديل'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('حذف'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade600,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(String label) {
    if (label.contains('عمل') || label.contains('مكتب')) {
      return Icons.work_outline;
    }
    return Icons.home_outlined;
  }
}

class _DefaultBadge extends StatelessWidget {
  const _DefaultBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'الافتراضي',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.scale(16),
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.scale(48)),
      child: const Column(
        children: [
          Icon(
            Icons.location_off_outlined,
            size: 56,
            color: AppColors.dotInactive,
          ),
          SizedBox(height: 14),
          Text(
            'لا توجد عناوين محفوظة',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'أضف عنواناً لنعرف أين نوصّل طلبك',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('تعذّر تحميل العناوين'),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
