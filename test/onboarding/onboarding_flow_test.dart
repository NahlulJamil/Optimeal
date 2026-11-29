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
      expect(find.text('Scan Groceries\nin Seconds'), findsOneWidget);
    },
  );

  testWidgets('Splash logo pops in, the text rises, then the logo pulses', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SplashScreen())),
    );

    double logoOpacity() => tester
        .widget<FadeTransition>(find.byKey(const Key('splash-logo')))
        .opacity
        .value;
    double textOpacity() => tester
        .widget<FadeTransition>(find.byKey(const Key('splash-brand-text')))
        .opacity
        .value;
    double logoScale() => tester
        .widget<ScaleTransition>(
          find.descendant(
            of: find.byKey(const Key('splash-logo')),
            matching: find.byType(ScaleTransition),
          ),
        )
        .scale
        .value;

    // Start: both hidden, logo small.
    expect(logoOpacity(), 0);
    expect(textOpacity(), 0);
    expect(logoScale(), lessThan(0.5));

    // 0.9 s: logo and text fully in, logo at its normal size.
    await tester.pump(const Duration(milliseconds: 900));
    expect(logoOpacity(), 1);
    expect(textOpacity(), 1);
    expect(logoScale(), moreOrLessEquals(1.0, epsilon: 0.001));

    // 1.45 s: soft pulse while the background turns green.
    await tester.pump(const Duration(milliseconds: 550));
    expect(logoScale(), greaterThan(1.05));

    // 1.9 s: back to normal size.
    await tester.pump(const Duration(milliseconds: 450));
    expect(logoScale(), moreOrLessEquals(1.0, epsilon: 0.001));

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('Splash skips the logo animation when motion is reduced', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const SplashScreen(),
        ),
      ),
    );

    final logo = tester.widget<FadeTransition>(
      find.byKey(const Key('splash-logo')),
    );
    expect(logo.opacity.value, 1);
    expect(find.text('Optimeal'), findsOneWidget);

    // Navigation still waits for the normal splash time.
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets(
    'OnboardingScreen advances through all 4 slides via next button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
      );

      // Slide 1
      expect(find.text('Scan Groceries\nin Seconds'), findsOneWidget);
      expect(
        find.text(
          'Snap a photo of your grocery haul or scan barcodes to log ingredients into your digital pantry instantly.',
        ),
        findsOneWidget,
      );
      expect(find.text('Lewati'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);

      // Tap next -> Slide 2
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(find.text('Track Expiry\nBefore It’s Too Late'), findsOneWidget);
      expect(find.text('Lewati'), findsOneWidget);

      // Tap next -> Slide 3
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(find.text('Stop Wasting\nGood Food & Money'), findsOneWidget);
      expect(find.text('Lewati'), findsOneWidget);

      // Tap next -> Slide 4 (Final CTA)
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(find.text('Cook Smarter\nwith AI Recipes'), findsOneWidget);
      expect(find.text('Lewati'), findsNothing);
      expect(
        find.widgetWithText(ElevatedButton, 'Get Started'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Log In'), findsOneWidget);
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

    expect(find.text('Cook Smarter\nwith AI Recipes'), findsOneWidget);
    expect(find.text('Lewati'), findsNothing);
    expect(find.widgetWithText(ElevatedButton, 'Get Started'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Log In'), findsOneWidget);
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

      await tester.tap(find.widgetWithText(ElevatedButton, 'Get Started'));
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

      await tester.tap(find.widgetWithText(TextButton, 'Log In'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kOnboardingCompletedKey), isTrue);
      expect(find.byType(LoginScreen), findsOneWidget);
    },
  );
}
