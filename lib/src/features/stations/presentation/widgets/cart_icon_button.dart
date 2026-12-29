import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../application/cart_providers.dart';
import '../my_carts_screen.dart';

/// زر «سلتي» في رأس الرئيسية، بجانب جرس التنبيهات وبنفس شكله. الشارة عدد
/// القطع في كل سلال المحطات ([CartsOverview.totalQuantity]).
class CartIconButton extends ConsumerWidget {
  const CartIconButton({super.key, this.color = AppColors.textPrimary});

  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartsOverviewProvider).totalQuantity;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Tooltip(
        message: 'سلتي',
        child: Semantics(
          button: true,
          label: count == 0 ? 'سلتي، فارغة' : 'سلتي، $count قطعة',
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              boxShadow: AppShadows.sm,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('cart-icon-button'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MyCartsScreen()),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Icon(Icons.shopping_basket_outlined, color: color, size: 22),
                    if (count > 0)
                      Positioned(
                        top: 4,
                        left: 3,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          constraints:
                              const BoxConstraints(minWidth: 17, minHeight: 17),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            count > 99 ? '99+' : '$count',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
