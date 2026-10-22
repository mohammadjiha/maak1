import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/skeletons.dart';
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
      appBar: AppBar(title: const Text('عناويني')),
      body: addressesAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (error, _) => AppErrorView(
          error: error,
          onRetry: () => ref.invalidate(addressesProvider),
        ),
        data: (addresses) => ListView(
          padding: EdgeInsets.fromLTRB(
            context.pagePadding,
            4,
            context.pagePadding,
            24,
          ),
          children: [
            if (addresses.isEmpty)
              const _EmptyState()
            else ...[
              const SectionHeader(
                title: 'اختر عنوان التوصيل',
                padding: EdgeInsets.only(top: 8, bottom: 12),
              ),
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
              icon: const Icon(Icons.add_location_alt_outlined, size: 19),
              label: const Text('إضافة عنوان جديد'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.5),
                    width: 1.5),
                foregroundColor: AppColors.primary,
                backgroundColor: AppColors.water50,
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
                  icon: const Icon(Icons.check_rounded, size: 20),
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
    final confirmed = await confirmAction(
      context,
      title: 'حذف العنوان؟',
      message: 'سيُحذف «${address.label}» نهائياً.',
      confirmLabel: 'حذف',
      cancelLabel: 'تراجع',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );

    if (confirmed) {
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
    final missingPin = !address.hasCoordinates;

    return Semantics(
      selected: isSelected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.water50 : AppColors.surface,
          borderRadius: AppRadius.card,
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.transparent,
            width: 1.6,
          ),
          boxShadow: isSelected ? null : AppShadows.md,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onSelect,
            borderRadius: AppRadius.card,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: missingPin
                              ? AppColors.dangerSoft
                              : (isSelected
                                  ? AppColors.surface
                                  : AppColors.water50),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _iconFor(address.label),
                          size: 21,
                          color: missingPin
                              ? AppColors.danger
                              : AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    address.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (address.isDefault) ...[
                                  const SizedBox(width: 8),
                                  const StatusBadge(label: 'الافتراضي'),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              address.summary,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (address.landmark.isNotEmpty)
                              Text(
                                address.landmark,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.dotInactive,
                      ),
                    ],
                  ),
                  // عنوان بلا دبوس لا يصلح للتوصيل — ننبّه ونوجّه للتعديل.
                  if (missingPin) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.dangerSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.error_outline_rounded,
                              size: 15, color: AppColors.danger),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'الموقع غير محدّد على الخريطة — اضغط «تعديل» لتحديده',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.dangerInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: Text(missingPin ? 'تحديد الموقع' : 'تعديل'),
                      ),
                      TextButton.icon(
                        onPressed: onDelete,
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 17),
                        label: const Text('حذف'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String label) {
    if (label.contains('عمل') || label.contains('مكتب')) {
      return Icons.work_outline_rounded;
    }
    return Icons.home_rounded;
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: EmptyState(
        icon: Icons.location_off_outlined,
        title: 'لا توجد عناوين محفوظة',
        message: 'أضف عنوانك وحدّده على الخريطة ليعرف المندوب وين يوصل.',
      ),
    );
  }
}
