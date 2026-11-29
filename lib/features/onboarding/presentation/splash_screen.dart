import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../main.dart';
import '../../auth/presentation/login_screen.dart';
import 'onboarding_screen.dart';

/// SharedPreferences key used to persist whether onboarding has been completed.
const String kOnboardingCompletedKey = 'onboarding_completed';

/// Two-phase animated splash screen for Optimeal:
/// - Phase 1 (0s – 1.2s): Background `#FFF3F0`, centered Optimeal leaf logo
///   (`assets/images/logo_optimeal.png`) and `"Optimeal"` text in `#0B5E2E`.
/// - Phase 2 (1.2s – 2.5s): Smooth transition to `#0B5E2E` background and
///   `#F2C94C` `"Optimeal"` brand text, then `pushReplacement` to
///   [OnboardingScreen] (or [AuthGate] if onboarding was already completed).
///
/// The logo pops in (fade + scale with a slight turn), the brand text rises in
/// right after, and the logo gives a soft pulse when the background turns
/// green. Animations are skipped when the phone asks for reduced motion.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.checkOnboardingCompletion = true});

  /// When `true`, checks [SharedPreferences] for [kOnboardingCompletedKey] and
  /// routes directly to the auth/home flow if onboarding was already completed.
  final bool checkOnboardingCompletion;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _phase1Duration = Duration(milliseconds: 1200);
  static const Duration _totalDuration = Duration(milliseconds: 2500);
  static const Duration _transitionDuration = Duration(milliseconds: 500);

  bool _isPhaseTwo = false;
  bool _onboardingCompleted = false;
  Timer? _phaseTimer;
  Timer? _navigationTimer;

  /// Drives the logo and text over the whole splash ([_totalDuration]).
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: _totalDuration,
  );

  /// Fractions of [_totalDuration] (2.5 s): logo 0–0.7 s, text 0.3–0.9 s,
  /// pulse 1.2–1.7 s together with the colour change.
  late final Animation<double> _logoOpacity = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.2, curve: Curves.easeOut),
  );
  late final Animation<double> _logoScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.4,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 28,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 20),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.08,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 10,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.08,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 10,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 32),
  ]).animate(_intro);
  late final Animation<double> _logoTurn = Tween(begin: -0.12, end: 0.0)
      .animate(
        CurvedAnimation(
          parent: _intro,
          curve: const Interval(0, 0.28, curve: Curves.easeOutBack),
        ),
      );
  late final Animation<double> _textOpacity = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.12, 0.36, curve: Curves.easeOut),
  );
  late final Animation<Offset> _textOffset =
      Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _intro,
          curve: const Interval(0.12, 0.36, curve: Curves.easeOutCubic),
        ),
      );

  @override
  void initState() {
    super.initState();
    unawaited(_intro.forward());
    _loadOnboardingState();

    _phaseTimer = Timer(_phase1Duration, () {
      if (!mounted) return;
      setState(() => _isPhaseTwo = true);
    });

    _navigationTimer = Timer(_totalDuration, _navigateToNext);
  }

  Future<void> _loadOnboardingState() async {
    if (!widget.checkOnboardingCompletion) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final completed = prefs.getBool(kOnboardingCompletedKey) ?? false;
      if (mounted) {
        _onboardingCompleted = completed;
      }
    } catch (_) {
      _onboardingCompleted = false;
    }
  }

  void _navigateToNext() {
    if (!mounted) return;
    final Widget destination;
    if (widget.checkOnboardingCompletion && _onboardingCompleted) {
      destination = Firebase.apps.isNotEmpty
          ? const AuthGate()
          : const LoginScreen();
    } else {
      destination = const OnboardingScreen();
    }

    Navigator.of(context)
        .pushReplacement(MaterialPageRoute<void>(builder: (_) => destination));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion: show the finished logo straight away.
    if (MediaQuery.disableAnimationsOf(context)) _intro.value = 1;
  }

  @override
  void dispose() {
    _intro.dispose();
    _phaseTimer?.cancel();
    _navigationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = _isPhaseTwo
        ? AppColors.onboardingPrimary
        : AppColors.splashPhase1Bg;
    final brandTextColor = _isPhaseTwo
        ? AppColors.splashAccentGold
        : AppColors.onboardingPrimary;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _isPhaseTwo
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: AnimatedContainer(
          duration: _transitionDuration,
          curve: Curves.easeInOut,
          width: double.infinity,
          height: double.infinity,
          color: backgroundColor,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FadeTransition(
                  key: const Key('splash-logo'),
                  opacity: _logoOpacity,
                  child: RotationTransition(
                    turns: _logoTurn,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: Image.asset(
                        'assets/images/logo_optimeal.png',
                        width: 72,
                        height: 75,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (context, error, stackTrace) {
                          return const _OptimealLogoFallback(size: 72);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FadeTransition(
                  key: const Key('splash-brand-text'),
                  opacity: _textOpacity,
                  child: SlideTransition(
                    position: _textOffset,
                    child: AnimatedDefaultTextStyle(
                      duration: _transitionDuration,
                      curve: Curves.easeInOut,
                      style: TextStyle(
                        fontFamily: AppTextStyles.brandFont,
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        fontVariations: const [FontVariation('wght', 600)],
                        color: brandTextColor,
                      ),
                      child: const Text('Optimeal'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean icon fallback for `assets/images/logo_optimeal.png` when the asset
/// has not been exported yet.
class _OptimealLogoFallback extends StatelessWidget {
  const _OptimealLogoFallback({this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size(size, size), painter: _LeafSproutPainter()),
          const Opacity(
            opacity: 0.01,
            child: Icon(Icons.eco_rounded, size: 48, color: Color(0xFF68B631)),
          ),
        ],
      ),
    );
  }
}

class _LeafSproutPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Left golden-yellow leaf lobe
    final leftLeaf = Path()
      ..moveTo(w * 0.48, h * 0.56)
      ..cubicTo(w * 0.24, h * 0.42, w * 0.18, h * 0.14, w * 0.34, h * 0.08)
      ..cubicTo(w * 0.46, h * 0.04, w * 0.54, h * 0.22, w * 0.48, h * 0.56)
      ..close();
    canvas.drawPath(
      leftLeaf,
      Paint()
        ..color = const Color(0xFFF2C94C)
        ..style = PaintingStyle.fill,
    );

    // Inner golden shade on left leaf
    final leftShade = Path()
      ..moveTo(w * 0.48, h * 0.56)
      ..cubicTo(w * 0.38, h * 0.38, w * 0.36, h * 0.18, w * 0.38, h * 0.08)
      ..cubicTo(w * 0.48, h * 0.08, w * 0.54, h * 0.24, w * 0.48, h * 0.56)
      ..close();
    canvas.drawPath(
      leftShade,
      Paint()
        ..color = const Color(0xFFE5B22C)
        ..style = PaintingStyle.fill,
    );

    // Right green leaf lobe
    final rightLeaf = Path()
      ..moveTo(w * 0.48, h * 0.56)
      ..cubicTo(w * 0.44, h * 0.24, w * 0.56, h * 0.05, w * 0.69, h * 0.09)
      ..cubicTo(w * 0.83, h * 0.14, w * 0.77, h * 0.44, w * 0.48, h * 0.56)
      ..close();
    canvas.drawPath(
      rightLeaf,
      Paint()
        ..color = const Color(0xFF7CB518)
        ..style = PaintingStyle.fill,
    );

    // Inner darker green shade on right leaf
    final rightShade = Path()
      ..moveTo(w * 0.48, h * 0.56)
      ..cubicTo(w * 0.56, h * 0.38, w * 0.66, h * 0.22, w * 0.74, h * 0.16)
      ..cubicTo(w * 0.80, h * 0.28, w * 0.72, h * 0.46, w * 0.48, h * 0.56)
      ..close();
    canvas.drawPath(
      rightShade,
      Paint()
        ..color = const Color(0xFF5C9E24)
        ..style = PaintingStyle.fill,
    );

    // Golden trailing tendril
    final goldenStem = Path()
      ..moveTo(w * 0.48, h * 0.56)
      ..quadraticBezierTo(w * 0.62, h * 0.74, w * 0.88, h * 0.72);
    canvas.drawPath(
      goldenStem,
      Paint()
        ..color = const Color(0xFFE5B22C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Green downward stem
    final greenStem = Path()
      ..moveTo(w * 0.48, h * 0.56)
      ..quadraticBezierTo(w * 0.44, h * 0.76, w * 0.54, h * 0.94);
    canvas.drawPath(
      greenStem,
      Paint()
        ..color = const Color(0xFF5C9E24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
