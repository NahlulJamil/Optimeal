import 'package:flutter_test/flutter_test.dart';
import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/menu/domain/menu_stock.dart';

final now = DateTime(2026, 12, 31, 10);

FoodItem food(String name, num? quantity, String? unit, {int days = 2}) =>
    FoodItem(
      foodId: '$name-$quantity-$days',
      userId: 'u',
      name: name,
      category: 'Vegetables',
      quantity: quantity,
      unit: unit,
      storageLocation: StorageLocation.fridge,
      purchaseDate: DateTime(2026, 12, 20),
      shelfLifeDays: 5,
      estimatedEndDate: DateTime(2026, 12, 31 + days),
      hasPhoto: false,
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 20),
    );

MenuIngredientNeed need(String? pantryName, num quantity, String unit) =>
    MenuIngredientNeed(
      name: pantryName ?? 'Garam',
      pantryName: pantryName,
      quantityPerPortion: quantity,
      unit: unit,
    );

MenuStock check(
  List<MenuIngredientNeed> ingredients,
  List<FoodItem> pantry, {
  int portions = 20,
}) => evaluateMenuStock(
  MenuNeed(name: 'Menu', dailyPortions: portions, ingredients: ingredients),
  pantry,
  now: now,
);

void main() {
  test('cukup: kebutuhan harian dibandingkan setelah konversi kg ke g', () {
    final result = check([need('Sawi', 30, 'g')], [food('Sawi', 0.6, 'kg')]);
    expect(result.status, MenuStockStatus.enough);
    expect(result.ingredients.single.need, 600);
    expect(result.ingredients.single.stock, 600);
    expect(result.ingredients.single.missing, 0);
  });

  test('kurang: menyebut selisih, termasuk ml dan liter', () {
    final result = check(
      [need('Santan', 100, 'ml')],
      [food('Santan', 1.5, 'Liter')],
    );
    expect(result.status, MenuStockStatus.short);
    expect(result.ingredients.single.missing, 500);
  });

  test('bahan yang tidak ada di Pantry berarti kurang', () {
    final result = check([need('Sawi', 30, 'g')], const []);
    expect(result.status, MenuStockStatus.short);
    expect(result.ingredients.single.stock, 0);
  });

  test('bahan bernama sama dijumlahkan tanpa membedakan huruf besar', () {
    final result = check(
      [need('Sawi', 30, 'g')],
      [food('sawi ', 400, 'g'), food('SAWI', 0.2, 'kg')],
    );
    expect(result.status, MenuStockStatus.enough);
  });

  test('hari terakhir estimasi masih dihitung, yang lewat tidak', () {
    final ingredients = [need('Sawi', 30, 'g')];
    expect(
      check(ingredients, [food('Sawi', 600, 'g', days: 0)]).status,
      MenuStockStatus.enough,
    );
    expect(
      check(ingredients, [food('Sawi', 600, 'g', days: -1)]).status,
      MenuStockStatus.short,
    );
  });

  test('belum bisa dicek: tidak menebak saat data kurang', () {
    final cases = {
      'belum dihubungkan': (need(null, 5, 'g'), food('Garam', 1, 'kg')),
      'nama hubungan kosong': (need(' ', 5, 'g'), food('Garam', 1, 'kg')),
      'jumlah kosong': (need('Sawi', 5, 'g'), food('Sawi', null, null)),
      'satuan kosong': (need('Sawi', 5, 'g'), food('Sawi', 5, ' ')),
      'satuan berbeda': (need('Sawi', 5, 'g'), food('Sawi', 9, 'ikat')),
      'massa dan volume': (need('Sawi', 5, 'g'), food('Sawi', 9, 'L')),
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      final result = check([value.$1], [value.$2]);
      expect(result.status, MenuStockStatus.unknown, reason: key);
      expect(result.ingredients.single.missing, isNull, reason: key);
    }
    expect(check(const [], const []).status, MenuStockStatus.unknown);
  });

  test('kurang mengalahkan belum bisa dicek', () {
    final result = check(
      [need(null, 5, 'g'), need('Sawi', 30, 'g')],
      [food('Sawi', 100, 'g')],
    );
    expect(result.status, MenuStockStatus.short);
  });

  test('sisa pembulatan biner tidak membuat stok pas menjadi kurang', () {
    final result = check(
      [need('Minyak', 0.1, 'L')],
      [food('Minyak', 0.1, 'L'), food('Minyak', 0.2, 'L')],
      portions: 3,
    );
    expect(result.status, MenuStockStatus.enough);
  });

  test('menusUsing memakai nama bahan Pantry yang dihubungkan', () {
    final menus = [
      MenuNeed(
        name: 'Dimsum Sawi',
        dailyPortions: 10,
        ingredients: [need('Sawi Hijau', 30, 'g'), need('sawi hijau', 5, 'g')],
      ),
      MenuNeed(
        name: 'Es Teh',
        dailyPortions: 10,
        ingredients: [need(null, 5, 'g')],
      ),
    ];
    expect(menusUsing('sawi hijau ', menus), ['Dimsum Sawi']);
    expect(menusUsing('Sawi', menus), isEmpty);
    expect(menusUsing('', menus), isEmpty);
  });
}
