import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/features/auth/presentation/register_screen.dart';

void main() {
  Future<void> pumpRegister(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: RegisterScreen())),
    );
    await tester.pump();
  }

  Future<void> fillValidForm(WidgetTester tester) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Sarah Putri');
    await tester.enterText(fields.at(1), 'sarah.putri@example.com');
    await tester.enterText(fields.at(2), 'optimeal1');
    await tester.enterText(fields.at(3), 'optimeal1');
  }

  testWidgets('shows every Figma field and the terms checkbox', (tester) async {
    await pumpRegister(tester);

    expect(find.text('Buat akunmu'), findsOneWidget);
    expect(find.text('Nama lengkap'), findsOneWidget);
    expect(find.text('Ulangi kata sandi'), findsOneWidget);
    expect(find.textContaining('Saya menyetujui Syarat'), findsOneWidget);
    expect(
      find.text('Pakai minimal 8 karakter, termasuk huruf dan angka.'),
      findsOneWidget,
    );
  });

  testWidgets('blocks registration until the terms are accepted', (
    tester,
  ) async {
    await pumpRegister(tester);
    await fillValidForm(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Buat akun'));
    await tester.pump();

    expect(
      find.text('Setujui Syarat & Ketentuan untuk melanjutkan.'),
      findsOneWidget,
    );
    // Tidak ada panggilan Firebase: tidak muncul banner error umum.
    expect(find.textContaining('Terjadi kesalahan'), findsNothing);
  });

  testWidgets('accepting the terms clears the warning', (tester) async {
    await pumpRegister(tester);
    await fillValidForm(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Buat akun'));
    await tester.pump();
    expect(
      find.text('Setujui Syarat & Ketentuan untuk melanjutkan.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('terms-checkbox')));
    await tester.pump();

    expect(
      find.text('Setujui Syarat & Ketentuan untuk melanjutkan.'),
      findsNothing,
    );
  });
}
