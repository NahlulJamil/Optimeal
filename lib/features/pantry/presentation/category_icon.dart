import 'package:material_ui/material_ui.dart';

import '../domain/shelf_life.dart';

/// Icon shown instead of the food photo when this device has none: barcode and
/// manual entries, or a photo taken on another device (PRD §12.3 note 1).
IconData categoryIcon(String category) => switch (normalizeCategory(category)) {
  'Vegetables' => Icons.eco_outlined,
  'Fruits' => Icons.spa_outlined,
  'Meat & Seafood' => Icons.set_meal_outlined,
  'Dairy' => Icons.local_drink_outlined,
  'Grains & Cereals' => Icons.rice_bowl_outlined,
  'Snacks & Beverages' => Icons.cookie_outlined,
  'Condiments & Spices' => Icons.soup_kitchen_outlined,
  _ => Icons.restaurant,
};
