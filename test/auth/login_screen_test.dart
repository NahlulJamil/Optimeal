import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/features/auth/presentation/login_screen.dart';

void main() {
  Future<void> pumpLogin(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: LoginScreen())),
    );
    await tester.pump();
  }

  testWidgets('shows the sign-in form', (tester) async {
    await pumpLogin(tester);

    expect(find.text('Selamat datang kembali!'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Kata sandi'), findsOneWidget);
    expect(find.text('Lupa kata sandi?'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
  });

  testWidgets('validates empty fields before calling Firebase', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump();

    expect(find.text('Isi alamat emailmu.'), findsOneWidget);
    expect(find.text('Isi kata sandimu.'), findsOneWidget);
  });

  testWidgets('flags an invalid email', (tester) async {
    await pumpLogin(tester);

    await tester.enterText(find.byType(TextFormField).first, 'not-an-email');
    await tester.enterText(find.byType(TextFormField).last, 'optimeal1');
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump();

    expect(find.text('Alamat email tidak valid.'), findsOneWidget);
  });

  testWidgets('opens the registration form', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Buat akun'));
    await tester.pumpAndSettle();

    expect(find.text('Buat akunmu'), findsOneWidget);
    expect(find.text('Ulangi kata sandi'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('opens the forgot password screen', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Lupa kata sandi?'));
    await tester.pumpAndSettle();

    expect(find.text('Atur ulang kata sandi'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Kirim tautan'), findsOneWidget);
  });
}
