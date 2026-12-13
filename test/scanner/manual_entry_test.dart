import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/connectivity/online_status.dart';
import 'package:optimeal/features/pantry/presentation/food_form_screen.dart';
import 'package:optimeal/features/scanner/presentation/scanner_screen.dart';

void main() {
  Future<ProviderContainer> pumpScanner(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: ScannerScreen())),
    );
    await tester.pump(const Duration(milliseconds: 500));
    return ProviderScope.containerOf(
      tester.element(find.byType(ScannerScreen)),
    );
  }

  testWidgets('Isi manual membuka form tanpa memindai', (tester) async {
    await pumpScanner(tester);

    await tester.tap(find.text('Isi manual'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byType(FoodFormScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Isi manual nonaktif saat offline', (tester) async {
    final container = await pumpScanner(tester);
    container.read(onlineStatusProvider.notifier).set(false);
    await tester.pump();

    await tester.tap(find.text('Isi manual'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byType(FoodFormScreen), findsNothing);
  });
}
