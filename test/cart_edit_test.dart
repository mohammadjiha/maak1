import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/domain/product.dart';

const _gallon = Product(
  id: 'g5',
  name: 'جالون 5 لتر',
  description: '',
  price: 1.5,
  category: ProductCategory.gallon,
  isAvailable: true,
);

const _carton = Product(
  id: 'c330',
  name: 'كرتونة',
  description: '',
  price: 2.5,
  category: ProductCategory.pack,
  isAvailable: true,
);

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  group('تعديل الطلب من السلة', () {
    test('زيادة الكمية تعدّل المجموع دون تكرار السطر', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 1);
      cart.setQuantity(_gallon, 4);

      expect(container.read(cartProvider('s1')).length, 1);
      expect(container.read(cartTotalProvider('s1')), closeTo(6.0, 0.001));
    });

    test('حذف صنف يُبقي البقية سليمة', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 2);
      cart.setQuantity(_carton, 3);

      cart.setQuantity(_gallon, 0);

      final lines = container.read(cartProvider('s1'));
      expect(lines.length, 1);
      expect(lines.first.product.id, 'c330');
      expect(container.read(cartTotalProvider('s1')), closeTo(7.5, 0.001));
    });

    test('حذف كل الأصناف يفرّغ السلة', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 2);
      cart.setQuantity(_carton, 1);

      cart.setQuantity(_gallon, 0);
      cart.setQuantity(_carton, 0);

      expect(container.read(cartProvider('s1')), isEmpty);
      expect(container.read(cartTotalProvider('s1')), 0);
    });

    test('عدد الجالونات يُحسب للحدّ الأدنى دون احتساب باقي الأصناف', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 3);
      cart.setQuantity(_carton, 10);

      final gallons = container
          .read(cartProvider('s1'))
          .where((line) => line.product.category == ProductCategory.gallon)
          .fold<int>(0, (sum, line) => sum + line.quantity);

      expect(gallons, 3);
    });
  });
}
