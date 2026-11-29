import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/theme/app_theme.dart';
import 'package:optimeal/features/home/application/home_providers.dart';
import 'package:optimeal/features/home/presentation/home_screen.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/pantry/data/pantry_repository.dart';
import 'package:optimeal/features/recipes/domain/recipe.dart';

import '../helpers/fakes.dart';

final _recipe = Recipe.tryParse({
  'recipeId': 'r_long',
  'name': 'Creamy Spinach and Mushroom Pasta',
  'description':
      'A rich pasta with fresh spinach, mushrooms and a garlic cream sauce.',
  'cuisine': 'Western',
  'cookingTechnique': 'Saute',
  'cookingTimeMinutes': 25,
  'ingredientsAvailable': ['150 g pasta', '100 g fresh spinach'],
  'ingredientsMissing': <String>[],
  'equipment': ['Pan'],
  'steps': ['Cook.'],
}, now: DateTime.utc(2026, 11, 29))!;

/// The phone's "Font size" setting must not break Home (PRD §7.3, §7.5).
void main() {
  setUpAll(() async {
    // Real glyph sizes; the default test font is much wider.
    final loader = FontLoader('Inter');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final bytes = File('assets/fonts/Inter-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
    testWidgets('Home fits at text scale $scale', (tester) async {
      await tester.binding.setSurfaceSize(const Size(384, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pantryRepositoryProvider.overrideWithValue(
              MockPantryRepository(
                loadFixture: () async =>
                    File('assets/fixtures/food_items.json').readAsStringSync(),
              ),
            ),
            photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
            kitchenNameProvider.overrideWithValue("Sarah's Kitchen"),
            homeRecipeProvider.overrideWithValue(AsyncData(_recipe)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Freezer'), findsOneWidget);
      await tester.scrollUntilVisible(find.text(_recipe.name), 200);
      expect(tester.takeException(), isNull);
    });
  }
}
