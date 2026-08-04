import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/data/address_repository.dart';
import 'package:maak/src/features/addresses/domain/address.dart';

const _home = Address(
  id: '',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  street: 'شارع الملك فيصل',
  building: '32',
  floor: 'الثالث',
  apartment: '8',
  landmark: 'خلف المسجد',
);

void main() {
  group('Address', () {
    test('يحفظ ويقرأ كل الحقول بلا فقدان', () {
      final restored = Address.fromMap('a1', _home.toMap());

      expect(restored.label, 'المنزل');
      expect(restored.city, 'العاصمة');
      expect(restored.district, 'قصبة عمان');
      expect(restored.street, 'شارع الملك فيصل');
      expect(restored.building, '32');
      expect(restored.apartment, '8');
      expect(restored.landmark, 'خلف المسجد');
    });

    test('الملخّص يجمع التفاصيل المتوفرة فقط', () {
      expect(_home.summary, contains('شارع الملك فيصل'));
      expect(_home.summary, contains('مبنى 32'));
      expect(_home.summary, contains('شقة 8'));
      expect(_home.summary, contains('زهران'));
    });

    test('الملخّص لا يترك فواصل معلّقة حين تنقص التفاصيل', () {
      const bare = Address(
        id: 'a2',
        label: 'مؤقت',
        city: 'إربد',
        district: 'الرمثا',
        region: 'الرمثا',
      );

      expect(bare.summary, 'الرمثا، إربد');
      expect(bare.summary.startsWith('،'), isFalse);
      expect(bare.summary.contains('—'), isFalse);
    });

    test('لا يكتب الإحداثيات إن لم تُحدَّد', () {
      expect(_home.toMap().containsKey('location'), isFalse);
      expect(_home.hasCoordinates, isFalse);
    });
  });

  group('DevAddressRepository', () {
    test('يضيف ويعدّل ويحذف', () async {
      final repository = DevAddressRepository();

      final id = await repository.add('u1', _home);
      var addresses = await repository.watch('u1').first;
      expect(addresses.length, 1);
      expect(addresses.first.label, 'المنزل');

      await repository.update(
        'u1',
        Address.fromMap(id, {..._home.toMap(), 'label': 'بيت العائلة'}),
      );
      addresses = await repository.watch('u1').first;
      expect(addresses.first.label, 'بيت العائلة');

      await repository.remove('u1', id);
      addresses = await repository.watch('u1').first;
      expect(addresses, isEmpty);
    });

    test('عنوان افتراضي واحد فقط في أي وقت', () async {
      final repository = DevAddressRepository();
      final first = await repository.add('u1', _home);
      final second = await repository.add(
        'u1',
        Address.fromMap('', {..._home.toMap(), 'label': 'العمل'}),
      );

      await repository.setDefault('u1', first);
      var addresses = await repository.watch('u1').first;
      expect(addresses.where((a) => a.isDefault).length, 1);

      await repository.setDefault('u1', second);
      addresses = await repository.watch('u1').first;
      expect(addresses.where((a) => a.isDefault).length, 1);
      expect(addresses.firstWhere((a) => a.isDefault).id, second);
    });
  });
}
