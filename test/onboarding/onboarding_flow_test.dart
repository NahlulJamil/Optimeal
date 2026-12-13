import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/theme/app_colors.dart';
import 'package:optimeal/features/auth/presentation/login_screen.dart';
import 'package:optimeal/features/auth/presentation/register_screen.dart';
import 'package:optimeal/features/onboarding/presentation/onboarding_screen.dart';
import 'package:optimeal/features/onboarding/presentation/splash_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'SplashScreen transitions from Phase 1 to Phase 2 and navigates to OnboardingScreen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SplashScreen())),
      );

      // Phase 1 (0s - 1.2s): Background #FFF3F0, text #0B5E2E.
      expect(find.text('Optimeal'), findsOneWidget);
      Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.splashPhase1Bg);

      // Advance past 1.2s into Phase 2: Background #0B5E2E, text #F2C94C.
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(milliseconds: 500));
      scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.onboardingPrimary);

      // Complete 2.5s total splash duration and settle navigation to OnboardingScreen.
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('Pindai Belanjaan\ndalam Sekejap'), findsOneWidget);
    },
  );

  testWidgets(
    'OnboardingScreen advances through all 4 slides via next button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
      );

      // Slide 1
      expect(find.text('Pindai Belanjaan\ndalam Sekejap'), findsOneWidget);
      expect(
        find.text(
          'Foto belanjaanmu atau pindai barcode untuk langsung mencatat bahan ke pantry digitalmu.',
        ),
        findsOneWidget,
      );
      expect(find.text('Lewati'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);

      // Tap next -> Slide 2
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(
        find.text('Pantau Masa Simpan\nSebelum Terlambat'),
        findsOneWidget,
      );
      expect(find.text('Lewati'), findsOneWidget);

      // Tap next -> Slide 3
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(find.text('Jangan Buang\nMakanan & Uang'), findsOneWidget);
      expect(find.text('Lewati'), findsOneWidget);

      // Tap next -> Slide 4 (Final CTA)
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(find.text('Masak Lebih Cerdas\ndengan Resep AI'), findsOneWidget);
      expect(find.text('Lewati'), findsNothing);
      expect(
        find.widgetWithText(ElevatedButton, 'Mulai Sekarang'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Masuk'), findsOneWidget);
    },
  );

  testWidgets('Lewati button jumps straight from Slide 1 to Slide 4', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
    );

    await tester.tap(find.widgetWithText(TextButton, 'Lewati'));
    await tester.pumpAndSettle();

    expect(find.text('Masak Lebih Cerdas\ndengan Resep AI'), findsOneWidget);
    expect(find.text('Lewati'), findsNothing);
    expect(
      find.widgetWithText(ElevatedButton, 'Mulai Sekarang'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Masuk'), findsOneWidget);
  });

  testWidgets(
    'Get Started persists onboarding completion and routes to RegisterScreen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Lewati'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Mulai Sekarang'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kOnboardingCompletedKey), isTrue);
      expect(find.byType(RegisterScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Log In persists onboarding completion and routes to LoginScreen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Lewati'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Masuk'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kOnboardingCompletedKey), isTrue);
      expect(find.byType(LoginScreen), findsOneWidget);
    },
  );
}
