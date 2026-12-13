import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/main.dart';

void main() {
  testWidgets('date picker uses the Indonesian locale of the app', (
    tester,
  ) async {
    late MaterialApp app;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          app = const OptimealApp().build(context) as MaterialApp;
          return const SizedBox();
        },
      ),
    );

    // Splash membutuhkan Firebase, jadi hanya pengaturan bahasanya yang dipakai.
    await tester.pumpWidget(
      MaterialApp(
        locale: app.locale,
        supportedLocales: app.supportedLocales,
        localizationsDelegates: app.localizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDatePicker(
              context: context,
              initialDate: DateTime(2026, 5, 18),
              firstDate: DateTime(2026),
              lastDate: DateTime(2027),
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    expect(find.text('Mei 2026'), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);
  });
}
