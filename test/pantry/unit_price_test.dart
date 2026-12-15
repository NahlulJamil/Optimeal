import 'package:flutter_test/flutter_test.dart';
import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/pantry/data/firestore_pantry_repository.dart';
import 'package:optimeal/features/pantry/presentation/food_form_entry.dart';

FoodItem _corn({num? unitPrice = 14000}) => FoodItem(
  foodId: 'f_1',
  userId: 'u',
  name: 'Jagung',
  category: 'Vegetables',
  quantity: 2,
  unit: 'kg',
  unitPrice: unitPrice,
  storageLocation: StorageLocation.fridge,
  purchaseDate: DateTime(2026, 12, 1),
  shelfLifeDays: 5,
  estimatedEndDate: DateTime(2026, 12, 6),
  hasPhoto: false,
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
);

void main() {
  test('harga tersimpan di Firestore; dokumen lama dibaca null', () {
    final doc = foodItemToFirestore(_corn()).cast<String, dynamic>();
    expect(foodItemFromFirestore('f_1', doc)!.unitPrice, 14000);
    doc.remove('unitPrice');
    expect(foodItemFromFirestore('f_1', doc)!.unitPrice, isNull);
  });

  test('copyWith membuang harga bila satuannya berubah', () {
    expect(_corn().copyWith(quantity: () => 1).unitPrice, 14000);
    expect(_corn().copyWith(unit: () => 'g').unitPrice, isNull);
    expect(
      _corn().copyWith(unit: () => 'g', unitPrice: () => 14).unitPrice,
      14,
    );
    expect(
      _corn().copyWith(unit: () => null, unitPrice: () => 14).unitPrice,
      isNull,
    );
  });

  group('form', () {
    test('mengubah jumlah saja mempertahankan harga', () {
      final e = FoodFormEntry.fromItem(_corn())..quantityText = '3 kg';
      expect(e.priceText, '14.000');
      expect(e.validate(), isNull);
      expect(e.applyTo(_corn()).unitPrice, 14000);
    });

    test('mengubah satuan mengosongkan harga lama', () {
      final e = FoodFormEntry.fromItem(_corn())..quantityText = '500 g';
      expect(e.priceIsStale, isTrue);
      expect(e.validate(), isNull);
      expect(e.applyTo(_corn()).unitPrice, isNull);
    });

    test('harga baru pada form yang sama tetap dipakai', () {
      final e = FoodFormEntry.fromItem(_corn())
        ..quantityText = '500 g'
        ..setPriceText('14');
      expect(e.priceIsStale, isFalse);
      expect(e.applyTo(_corn()).unitPrice, 14);
    });

    test('harga tanpa satuan atau bukan angka ditolak', () {
      final e = FoodFormEntry.fromItem(_corn(unitPrice: null))
        ..quantityText = ''
        ..setPriceText('14.000');
      expect(e.validate(), contains('satuan'));
      e
        ..quantityText = '1 kg'
        ..setPriceText('murah');
      expect(e.validate(), contains('harga'));
    });
  });
}
