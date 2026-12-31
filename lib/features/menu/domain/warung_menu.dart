import '../../agent/domain/agent_policy.dart' show round3;
import 'menu_stock.dart';

/// Batas isi menu (Contracts §3.10). Worker melewati menu di luar batas ini,
/// jadi form wajib menegakkannya.
abstract final class MenuLimits {
  static const int name = 120;
  static const int dailyPortions = 1000;
  static const int ingredients = 30;
  static const int ingredientName = 80;
  static const int unit = 20;
}

/// `users/{uid}/menus/{menuId}` (Contracts §3.10).
class WarungMenu {
  const WarungMenu({
    required this.menuId,
    required this.name,
    required this.dailyPortions,
    required this.ingredients,
    required this.createdAt,
    required this.updatedAt,
  });

  final String menuId;
  final String name;
  final int dailyPortions;
  final List<MenuIngredientNeed> ingredients;
  final DateTime createdAt;
  final DateTime updatedAt;

  MenuNeed get need => MenuNeed(
    name: name,
    dailyPortions: dailyPortions,
    ingredients: ingredients,
  );

  /// `null` untuk dokumen rusak. Aturannya sama dengan `worker/src/menus.ts`.
  static WarungMenu? tryParse(String id, Map<String, Object?> data) {
    final name = _text(data['name'], MenuLimits.name);
    final portions = data['dailyPortions'];
    final created = data['createdAt'];
    final updated = data['updatedAt'];
    final ingredients = parseMenuIngredients(data['ingredients']);
    if (name == null ||
        portions is! num ||
        portions != portions.roundToDouble() ||
        portions < 1 ||
        portions > MenuLimits.dailyPortions ||
        created is! DateTime ||
        ingredients.isEmpty) {
      return null;
    }
    return WarungMenu(
      menuId: id,
      name: name,
      dailyPortions: portions.toInt(),
      ingredients: ingredients,
      createdAt: created,
      updatedAt: updated is DateTime ? updated : created,
    );
  }

  Map<String, Object?> toMap() => {
    'menuId': menuId,
    'name': name,
    'dailyPortions': dailyPortions,
    'ingredients': [
      for (final i in ingredients)
        {
          'name': i.name,
          'pantryName': i.pantryName,
          'quantityPerPortion': i.quantityPerPortion,
          'unit': i.unit,
        },
    ],
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// Membaca daftar bahan dari Firestore atau `POST /analyze-menu`. Entri cacat
/// dibuang.
List<MenuIngredientNeed> parseMenuIngredients(Object? raw) {
  if (raw is! List) return const [];
  final result = <MenuIngredientNeed>[];
  for (final entry in raw) {
    if (result.length >= MenuLimits.ingredients) break;
    if (entry is! Map) continue;
    final name = _text(entry['name'], MenuLimits.ingredientName);
    final unit = _text(entry['unit'], MenuLimits.unit);
    final quantity = entry['quantityPerPortion'];
    if (name == null || unit == null || quantity is! num) continue;
    if (!quantity.isFinite || round3(quantity) <= 0) continue;
    result.add(
      MenuIngredientNeed(
        name: name,
        pantryName: _text(entry['pantryName'], MenuLimits.ingredientName),
        quantityPerPortion: round3(quantity),
        unit: unit,
      ),
    );
  }
  return result;
}

String? _text(Object? value, int max) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty) return null;
  return text.length > max ? text.substring(0, max) : text;
}
