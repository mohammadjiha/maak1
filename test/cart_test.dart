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
  name: 'كرتونة 330 مل',
  description: '',
  price: 2.5,
  category: ProductCategory.pack,
  isAvailable: true,
);

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  group('السلة', () {
    test('تبدأ فارغة ومجموعها صفر', () {
      expect(container.read(cartProvider('s1')), isEmpty);
      expect(container.read(cartTotalProvider('s1')), 0);
      expect(container.read(cartCountProvider('s1')), 0);
    });

    test('تحسب المجموع لعدة منتجات', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 2); // 3.00
      cart.setQuantity(_carton, 1); // 2.50

      expect(container.read(cartTotalProvider('s1')), closeTo(5.5, 0.001));
      expect(container.read(cartCountProvider('s1')), 3);
    });

    test('تعديل الكمية يستبدل السطر ولا يكرّره', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 2);
      cart.setQuantity(_gallon, 5);

      expect(container.read(cartProvider('s1')).length, 1);
      expect(container.read(cartCountProvider('s1')), 5);
    });

    test('الكمية صفر تحذف المنتج من السلة', () {
      final cart = container.read(cartProvider('s1').notifier);
      cart.setQuantity(_gallon, 3);
      cart.setQuantity(_gallon, 0);

      expect(container.read(cartProvider('s1')), isEmpty);
      expect(container.read(cartTotalProvider('s1')), 0);
    });

    test('سلة كل محطة مستقلة عن الأخرى', () {
      container.read(cartProvider('s1').notifier).setQuantity(_gallon, 2);

      expect(container.read(cartCountProvider('s1')), 2);
      expect(container.read(cartCountProvider('s2')), 0);
    });
  });

  group('Product', () {
    test('يقرأ الحقول من Firestore', () {
      final product = Product.fromMap('p1', {
        'name': 'جالون',
        'price': 1.75,
        'category': 'bottle',
        'isAvailable': false,
      });

      expect(product.name, 'جالون');
      expect(product.price, 1.75);
      expect(product.category, ProductCategory.bottle);
      expect(product.isAvailable, isFalse);
    });

    test('تصنيف غير معروف يعود إلى الجالونات', () {
      expect(
        Product.fromMap('p2', {'category': 'unknown'}).category,
        ProductCategory.gallon,
      );
    });
  });
}
