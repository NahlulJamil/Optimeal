import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/pantry/presentation/food_form_entry.dart';
import 'package:optimeal/features/pantry/presentation/food_form_screen.dart';

void main() {
  Future<void> pumpForm(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(411, 914)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 40, bottom: 48)
      ..viewPadding = const FakeViewPadding(top: 40, bottom: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: FoodFormScreen.add(
            entries: [
              FoodFormEntry(
                name: '',
                category: 'Others',
                location: StorageLocation.fridge,
                purchaseDate: DateTime(2026, 12, 13),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('tombol simpan berada di atas bilah navigasi', (tester) async {
    await pumpForm(tester);
    expect(
      tester.getRect(find.text('Tambah Bahan')).bottom,
      lessThan(914 - 48),
    );
  });

  testWidgets('kolom nama tidak tertutup tombol saat keyboard terbuka', (
    tester,
  ) async {
    await pumpForm(tester);
    await tester.showKeyboard(find.byType(TextField).first);
    tester.view
      ..viewInsets = const FakeViewPadding(bottom: 385)
      ..padding = const FakeViewPadding(top: 40);
    await tester.pumpAndSettle();

    final field = tester.getRect(find.byType(TextField).first);
    final button = tester.getRect(
      find.ancestor(
        of: find.text('Tambah Bahan'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(field.bottom, lessThanOrEqualTo(button.top));
  });
}
