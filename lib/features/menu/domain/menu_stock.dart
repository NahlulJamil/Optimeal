import '../../../core/models/food_item.dart';
import '../../agent/domain/agent_policy.dart' show round3;
import '../../pantry/domain/shelf_life.dart';

/// Status bahan sebuah menu (Contracts §2.9).
///
/// Aturannya harus sama dengan `worker/src/menu.ts`, supaya layar Menu dan
/// Agen Dapur tidak pernah memberi jawaban berbeda.
enum MenuStockStatus {
  enough('Cukup'),
  short('Kurang'),
  unknown('Belum bisa dicek');

  const MenuStockStatus(this.label);

  final String label;
}

/// Bagian menu yang dibutuhkan untuk menghitung stok (Contracts §3.10).
class MenuNeed {
  const MenuNeed({
    required this.name,
    required this.dailyPortions,
    required this.ingredients,
  });

  final String name;
  final int dailyPortions;
  final List<MenuIngredientNeed> ingredients;
}

class MenuIngredientNeed {
  const MenuIngredientNeed({
    required this.name,
    required this.quantityPerPortion,
    required this.unit,
    this.pantryName,
  });

  final String name;

  /// Nama bahan di Pantry yang dipilih pemilik; kosong bila belum dihubungkan.
  final String? pantryName;
  final num quantityPerPortion;
  final String unit;
}

class MenuIngredientStock {
  const MenuIngredientStock({
    required this.ingredient,
    required this.need,
    required this.stock,
    required this.status,
  });

  final MenuIngredientNeed ingredient;

  /// Kebutuhan sehari, dalam satuan bahan menu.
  final num need;

  /// Stok dalam satuan bahan menu; `null` bila belum bisa dicek.
  final num? stock;
  final MenuStockStatus status;

  /// Jumlah yang masih kurang; 0 bila cukup, `null` bila belum bisa dicek.
  num? get missing {
    final s = stock;
    if (s == null) return null;
    return s >= need ? 0 : round3(need - s);
  }
}

class MenuStock {
  const MenuStock({required this.status, required this.ingredients});

  final MenuStockStatus status;
  final List<MenuIngredientStock> ingredients;
}

/// Kurang mengalahkan Belum bisa dicek: satu bahan yang pasti kurang sudah
/// cukup untuk memberi tahu pemilik.
MenuStock evaluateMenuStock(
  MenuNeed menu,
  Iterable<FoodItem> pantry, {
  DateTime? now,
}) {
  final ingredients = [
    for (final i in menu.ingredients)
      _checkIngredient(i, menu.dailyPortions, pantry, now),
  ];
  bool any(MenuStockStatus s) => ingredients.any((i) => i.status == s);
  return MenuStock(
    status: any(MenuStockStatus.short)
        ? MenuStockStatus.short
        : ingredients.isEmpty || any(MenuStockStatus.unknown)
        ? MenuStockStatus.unknown
        : MenuStockStatus.enough,
    ingredients: ingredients,
  );
}

MenuIngredientStock _checkIngredient(
  MenuIngredientNeed ingredient,
  int dailyPortions,
  Iterable<FoodItem> pantry,
  DateTime? now,
) {
  final need = round3(ingredient.quantityPerPortion * dailyPortions);
  MenuIngredientStock result(num? stock) => MenuIngredientStock(
    ingredient: ingredient,
    need: need,
    stock: stock,
    status: stock == null
        ? MenuStockStatus.unknown
        : stock >= need
        ? MenuStockStatus.enough
        : MenuStockStatus.short,
  );

  final key = _nameKey(ingredient.pantryName);
  if (key.isEmpty) return result(null);

  num total = 0;
  for (final item in pantry) {
    if (_nameKey(item.name) != key || daysLeft(item, now: now) < 0) continue;
    final quantity = item.quantity;
    final unit = item.unit;
    if (quantity == null || unit == null || unit.trim().isEmpty) {
      return result(null);
    }
    final converted = convertQuantity(quantity, unit, ingredient.unit);
    if (converted == null) return result(null);
    total += converted;
  }
  return result(round3(total));
}

/// Nama menu yang memakai bahan Pantry bernama [foodName].
List<String> menusUsing(String foodName, Iterable<MenuNeed> menus) {
  final key = _nameKey(foodName);
  if (key.isEmpty) return const [];
  return [
    for (final m in menus)
      if (m.ingredients.any((i) => _nameKey(i.pantryName) == key)) m.name,
  ];
}

String _nameKey(String? name) => (name ?? '').trim().toLowerCase();

const Map<String, String> _unitAliases = {
  'g': 'g',
  'gr': 'g',
  'gram': 'g',
  'grams': 'g',
  'kg': 'kg',
  'kilo': 'kg',
  'kilogram': 'kg',
  'ml': 'ml',
  'mililiter': 'ml',
  'l': 'l',
  'liter': 'l',
  'litre': 'l',
};

/// Hanya massa dan volume yang boleh dikonversi.
const Map<String, (String base, int factor)> _convertible = {
  'g': ('g', 1),
  'kg': ('g', 1000),
  'ml': ('ml', 1),
  'l': ('ml', 1000),
};

/// Jumlah dalam satuan [to], atau `null` bila satuannya tidak sebanding.
num? convertQuantity(num quantity, String from, String to) {
  String normalize(String unit) {
    final key = unit.trim().toLowerCase();
    return _unitAliases[key] ?? key;
  }

  final a = normalize(from);
  final b = normalize(to);
  if (a == b) return quantity;
  final source = _convertible[a];
  final target = _convertible[b];
  if (source == null || target == null || source.$1 != target.$1) return null;
  return quantity * source.$2 / target.$2;
}
