import 'package:flutter_test/flutter_test.dart';
import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/pantry/domain/shelf_life.dart';
import 'package:optimeal/features/pantry/presentation/food_form_entry.dart';

void main() {
  group('estimatedEndDate', () {
    test('is purchaseDate + shelfLifeDays', () {
      expect(
        computeEstimatedEndDate(DateTime(2026, 11, 7), 4),
        DateTime(2026, 11, 11),
      );
    });

    test('crosses month and year boundaries', () {
      expect(
        computeEstimatedEndDate(DateTime(2026, 12, 30), 3),
        DateTime(2027, 1, 2),
      );
    });
  });

  group('daysLeft / badge', () {
    FoodItem item(DateTime end) => FoodItem(
      foodId: 'f',
      userId: 'u',
      name: 'Milk',
      category: 'Dairy',
      storageLocation: StorageLocation.fridge,
      purchaseDate: DateTime(2026, 11, 1),
      shelfLifeDays: 1,
      estimatedEndDate: end,
      hasPhoto: false,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );
    final now = DateTime(2026, 11, 20, 15, 30);

    test('counts calendar days, ignoring the time of day', () {
      expect(daysLeft(item(DateTime(2026, 11, 22)), now: now), 2);
      expect(daysLeft(item(DateTime(2026, 11, 20)), now: now), 0);
      expect(daysLeft(item(DateTime(2026, 11, 18)), now: now), -2);
    });

    test('labels never say spoiled', () {
      expect(daysLeftLabel(0), 'Pakai hari ini');
      expect(daysLeftLabel(1), 'Sisa 1 hari');
      expect(daysLeftLabel(5), 'Sisa 5 hari');
      expect(daysLeftLabel(-1), 'Lewat estimasi');
    });

    test('urgency colors follow the Figma rows', () {
      expect(urgencyFor(0), ShelfUrgency.today);
      expect(urgencyFor(2), ShelfUrgency.soon);
      expect(urgencyFor(3), ShelfUrgency.soon);
      expect(urgencyFor(5), ShelfUrgency.fresh);
    });
  });

  group('resolveShelfLifeDays', () {
    const estimate = ShelfLifeEstimate(
      roomTemperature: 1,
      fridge: 4,
      freezer: 30,
    );

    test('picks the value for the chosen location', () {
      expect(
        resolveShelfLifeDays(
          location: StorageLocation.freezer,
          estimate: estimate,
          category: 'Fruits',
        ),
        30,
      );
    });

    test('a manual value wins', () {
      expect(
        resolveShelfLifeDays(
          location: StorageLocation.freezer,
          estimate: estimate,
          category: 'Fruits',
          manualDays: 9,
        ),
        9,
      );
    });

    test('falls back to the catalog when the AI gave nothing valid', () {
      expect(
        resolveShelfLifeDays(
          location: StorageLocation.fridge,
          estimate: null,
          category: 'Fruit',
        ),
        fallbackShelfLifeCatalog['Fruits']!.fridge,
      );
    });
  });

  group('catalog values by name', () {
    int fridge(String name, [String category = 'Condiments & Spices']) =>
        fallbackEstimateFor(category, name: name).fridge;

    test('fresh items do not get the dry-goods value', () {
      expect(fridge('Jahe'), 14);
      expect(fridge('Bawang Putih kupas'), 3);
      expect(fridge('bawang merah'), 60);
      expect(fridge('Cabai rawit'), 7);
      expect(fridge(' Cabe  merah'), 7);
      expect(fridge('Jahe', 'Others'), 14);
      expect(
        fallbackEstimateFor('Bread', name: 'Roti tawar').roomTemperature,
        14,
      );
    });

    test('processed and other items keep the category value', () {
      for (final name in [
        '',
        'Jahe bubuk',
        'Bawang merah goreng',
        'Saus cabai',
        'Jahenya',
        'Kecap manis',
      ]) {
        expect(fridge(name), 365, reason: name);
      }
    });

    test('the form follows a typed name until the user sets a date', () {
      final entry = FoodFormEntry(
        name: '',
        category: 'Condiments & Spices',
        location: StorageLocation.fridge,
        purchaseDate: DateTime(2026, 12, 1),
      );
      expect(entry.shelfLifeDays, 365);
      entry.name = 'Jahe';
      expect(entry.shelfLifeDays, 14);
      entry.location = StorageLocation.roomTemperature;
      expect(entry.shelfLifeDays, 2);
      entry.name = 'Jahe bubuk';
      expect(entry.shelfLifeDays, 180);
      entry.setEstimatedEndDate(DateTime(2026, 12, 11));
      entry.name = 'Jahe';
      expect(entry.shelfLifeDays, 10);
    });

    test('an AI estimate wins over the name value', () {
      final entry = FoodFormEntry(
        name: 'Jahe',
        category: 'Condiments & Spices',
        location: StorageLocation.fridge,
        purchaseDate: DateTime(2026, 12, 1),
        estimate: const ShelfLifeEstimate(
          roomTemperature: 5,
          fridge: 20,
          freezer: 150,
        ),
      );
      expect(entry.shelfLifeDays, 20);
    });
  });

  test('ShelfLifeEstimate.tryParse rejects missing or < 1 values', () {
    expect(
      ShelfLifeEstimate.tryParse({
        'room_temperature': 1,
        'fridge': 4,
        'freezer': 30,
      })?.fridge,
      4,
    );
    expect(
      ShelfLifeEstimate.tryParse({'room_temperature': 1, 'fridge': 4}),
      isNull,
    );
    expect(
      ShelfLifeEstimate.tryParse({
        'room_temperature': 0,
        'fridge': 4,
        'freezer': 30,
      }),
      isNull,
    );
    expect(ShelfLifeEstimate.tryParse('oops'), isNull);
  });

  test('normalizeCategory maps AI/fixture values to the Figma list', () {
    expect(normalizeCategory('Fruit'), 'Fruits');
    expect(normalizeCategory('vegetable'), 'Vegetables');
    expect(normalizeCategory('Dairy'), 'Dairy');
    expect(normalizeCategory('Unknown thing'), 'Others');
  });

  test(
    'categoryLabel gives every stored category its own Indonesian label',
    () {
      final labels = foodCategories.map(categoryLabel).toList();
      expect(labels.toSet(), hasLength(foodCategories.length));
      expect(labels.toSet().intersection(foodCategories.toSet()), isEmpty);
      expect(categoryLabel('Fruit'), 'Buah');
      expect(categoryLabel('Unknown thing'), 'Lainnya');
    },
  );
}
