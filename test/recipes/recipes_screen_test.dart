import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/connectivity/online_status.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/recipes/application/recipe_providers.dart';
import 'package:optimeal/features/recipes/data/recipe_ai_client.dart';
import 'package:optimeal/features/recipes/presentation/recipes_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

Widget _app() => ProviderScope(
  overrides: [
    pantryRepositoryProvider.overrideWithValue(fixtureRepository()),
    photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
    recipeFixtureLoaderProvider.overrideWithValue(
      () => File('assets/fixtures/recipes.json').readAsString(),
    ),
    recipeAiClientProvider.overrideWithValue(
      MockRecipeAiClient(
        latency: Duration.zero,
        loadFixture: () =>
            File('assets/fixtures/ai_responses.json').readAsString(),
      ),
    ),
  ],
  child: const MaterialApp(home: RecipesScreen()),
);

Future<void> _pumpApp(WidgetTester tester, {Widget? app}) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(app ?? _app());
    // Wait in real time for the pantry and the recipe data (fixture files,
    // shared preferences); a fixed short delay was flaky on slow machines.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RecipesScreen)),
    );
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while ((!container.read(pantryControllerProvider).hasValue ||
            !container.read(recipesControllerProvider).hasValue) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows the Figma filters and the cached recipes', (tester) async {
    await _pumpApp(tester);

    expect(find.text('Recipe'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);
    expect(find.text('Cuisine'), findsOneWidget);
    expect(find.text('Search specific ingredients...'), findsOneWidget);
    expect(find.text('Generate recipes'), findsOneWidget);
    expect(find.text('Spinach Pasta'), findsOneWidget);
  });

  testWidgets('favorites tab is empty until a recipe is saved', (tester) async {
    await _pumpApp(tester);

    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();

    expect(find.text('No favorite recipes yet'), findsOneWidget);
    expect(find.text('Spinach Pasta'), findsNothing);
  });

  testWidgets('opens a recipe and switches detail tabs', (tester) async {
    await _pumpApp(tester);

    await tester.tap(find.text('Spinach Pasta'));
    await tester.pumpAndSettle();

    expect(find.text('Cooking Time'), findsOneWidget);
    expect(find.text('15 min'), findsOneWidget);
    expect(find.text('150 g pasta'), findsOneWidget);

    // The tabs sit below the fold on the small test screen.
    await tester.ensureVisible(find.text('Equipment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Equipment'));
    await tester.pumpAndSettle();
    expect(find.text('Cooking pot'), findsOneWidget);

    await tester.ensureVisible(find.text('Instructions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instructions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Boil the pasta'), findsOneWidget);
  });

  testWidgets('Cooking Time and Cuisine cards have the same size', (
    tester,
  ) async {
    // A narrow phone makes "Cooking Time" wrap onto two lines; the cards must
    // still line up.
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpApp(tester);

    await tester.tap(find.text('Spinach Pasta'));
    await tester.pumpAndSettle();

    final cooking = tester.getSize(
      find.byKey(const Key('recipe-info-cooking-time')),
    );
    final cuisine = tester.getSize(
      find.byKey(const Key('recipe-info-cuisine')),
    );
    expect(cooking, cuisine);
  });

  testWidgets('a long cuisine wraps instead of being cut off', (tester) async {
    // Narrow screen and a large phone font size, as on the test phone.
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.binding.setSurfaceSize(const Size(320, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpApp(tester);

    await tester.ensureVisible(find.text('Banana Oat Bowl'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Banana Oat Bowl'));
    await tester.pumpAndSettle();

    final card = find.byKey(const Key('recipe-info-cuisine'));
    final value = find.descendant(of: card, matching: find.text('Indonesian'));
    expect(value, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: value, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(card),
      tester.getSize(find.byKey(const Key('recipe-info-cooking-time'))),
    );
  });

  testWidgets('generate is disabled with an explanation while offline', (
    tester,
  ) async {
    final offlineApp = ProviderScope(
      overrides: [
        pantryRepositoryProvider.overrideWithValue(fixtureRepository()),
        photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
        recipeFixtureLoaderProvider.overrideWithValue(
          () => File('assets/fixtures/recipes.json').readAsString(),
        ),
        onlineStatusProvider.overrideWith(_OfflineStatus.new),
      ],
      child: const MaterialApp(home: RecipesScreen()),
    );
    await _pumpApp(tester, app: offlineApp);

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Generate recipes'),
    );
    expect(button.onPressed, isNull);
    expect(find.textContaining('You are offline'), findsWidgets);
  });
}

class _OfflineStatus extends OnlineStatus {
  @override
  bool build() => false;
}
