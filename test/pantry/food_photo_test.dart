import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/home/application/home_providers.dart';
import 'package:optimeal/features/home/presentation/home_screen.dart';
import 'package:optimeal/features/notification/application/notification_providers.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/pantry/data/pantry_repository.dart';
import 'package:optimeal/features/pantry/data/photo_store.dart';
import 'package:optimeal/features/pantry/presentation/category_icon.dart';
import 'package:optimeal/features/pantry/presentation/food_detail_screen.dart';
import 'package:optimeal/features/pantry/presentation/food_form_screen.dart';
import 'package:optimeal/features/pantry/presentation/pantry_screen.dart';
import 'package:optimeal/features/pantry/presentation/widgets/food_list_tile.dart';
import 'package:optimeal/features/scanner/application/scanner_providers.dart';
import 'package:optimeal/features/scanner/data/ai_client.dart';

/// 1×1 PNG, standing in for the thumbnail made by the scanner.
final Uint8List _thumbnail = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
  'hKmMIQAAAABJRU5ErkJggg==',
);

/// Real files in a temporary folder, written synchronously because async file
/// I/O never completes inside `testWidgets`.
class _SyncPhotoStore extends PhotoStore {
  _SyncPhotoStore(this.dir) : super(baseDir: () async => dir);

  final Directory dir;

  File _file(String foodId) => File('${dir.path}/$foodId.jpg');

  @override
  Future<File> save(String foodId, Uint8List bytes) async =>
      _file(foodId)..writeAsBytesSync(bytes);

  @override
  Future<File?> find(String foodId) async {
    final file = _file(foodId);
    return file.existsSync() ? file : null;
  }
}

MockPantryRepository _emptyRepository() =>
    MockPantryRepository(loadFixture: () async => '[]');

/// The photo file shown inside [within], or `null` when no photo is shown.
String? _shownPhoto(WidgetTester tester, Finder within) {
  final images = tester
      .widgetList<Image>(
        find.descendant(of: within, matching: find.byType(Image)),
      )
      .map((w) => w.image)
      .whereType<FileImage>();
  return images.isEmpty ? null : images.single.file.path;
}

void main() {
  late Directory dir;
  late _SyncPhotoStore photos;
  late MockPantryRepository repo;
  late ProviderContainer container;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('food_photo_test');
    photos = _SyncPhotoStore(dir);
    repo = _emptyRepository();
  });

  tearDown(() {
    imageCache.clear();
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows may still hold the image file; the temp folder is disposable.
    }
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    container = ProviderContainer(
      overrides: [
        pantryRepositoryProvider.overrideWithValue(repo),
        photoStoreProvider.overrideWithValue(photos),
        kitchenNameProvider.overrideWithValue('Kitchen'),
        homeRecipeProvider.overrideWithValue(const AsyncData(null)),
        expiringSoonProvider.overrideWithValue(const []),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Saves a scan result through the real "Food Details" form.
  Future<FoodItem> scanAndSave(WidgetTester tester) async {
    final entry = entryFromAnalysis(
      const FoodAnalysis(name: 'Pear', category: 'Fruits', confidence: 0.9),
      photo: _thumbnail,
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => FoodFormScreen.add(entries: [entry]),
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Food'));
    await tester.pumpAndSettle();
    return container.read(pantryControllerProvider).value!.single;
  }

  testWidgets('a scanned food shows its photo in the Pantry list', (
    tester,
  ) async {
    await pump(tester, const PantryScreen());
    final item = await scanAndSave(tester);

    expect(item.hasPhoto, isTrue);
    expect(
      File('${dir.path}/${item.foodId}.jpg').readAsBytesSync(),
      _thumbnail,
    );
    expect(
      _shownPhoto(tester, find.byType(FoodListTile)),
      endsWith('${item.foodId}.jpg'),
    );
  });

  testWidgets('a scanned food shows its photo on Home and Detail Food', (
    tester,
  ) async {
    await pump(tester, const HomeScreen());
    final item = await scanAndSave(tester);

    expect(
      _shownPhoto(tester, find.byType(FoodListTile)),
      endsWith('${item.foodId}.jpg'),
    );

    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => FoodDetailScreen(foodId: item.foodId),
          ),
        );
    await tester.pumpAndSettle();
    expect(
      _shownPhoto(tester, find.byType(FoodDetailScreen)),
      endsWith('${item.foodId}.jpg'),
    );
  });

  // Barcode results carry no photo, and a photo saved on another device is not
  // here either (PRD §12.3 note 1).
  for (final hasPhoto in [false, true]) {
    testWidgets(
      'without a local file the category icon is shown (hasPhoto: $hasPhoto)',
      (tester) async {
        await repo.add(
          FoodDraft(
            name: 'Ultra milk full cream',
            category: 'Dairy',
            storageLocation: StorageLocation.fridge,
            purchaseDate: DateTime(2026, 11, 29),
            shelfLifeDays: 7,
            hasPhoto: hasPhoto,
          ),
        );
        await pump(tester, const PantryScreen());

        final tile = find.byType(FoodListTile);
        expect(_shownPhoto(tester, tile), isNull);
        expect(
          find.descendant(
            of: tile,
            matching: find.byIcon(Icons.local_drink_outlined),
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Ultra milk full cream'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(FoodDetailScreen),
            matching: find.byIcon(Icons.local_drink_outlined),
          ),
          findsOneWidget,
        );
      },
    );
  }

  test('every category except Others has its own icon', () {
    expect(categoryIcon('Others'), Icons.restaurant);
    expect(categoryIcon('something unknown'), Icons.restaurant);
    expect(categoryIcon('milk'), Icons.local_drink_outlined);
    final icons = [
      'Vegetables',
      'Fruits',
      'Meat & Seafood',
      'Dairy',
      'Grains & Cereals',
      'Snacks & Beverages',
      'Condiments & Spices',
      'Others',
    ].map(categoryIcon).toSet();
    expect(icons, hasLength(8));
  });

  test('PhotoStore saves on the device and forgets deleted photos', () async {
    final store = PhotoStore(baseDir: () async => dir);

    expect(await store.find('food_1'), isNull);
    await store.save('food_1', _thumbnail);
    expect((await store.find('food_1'))!.readAsBytesSync(), _thumbnail);

    await store.delete('food_1');
    expect(await store.find('food_1'), isNull);
  });
}
