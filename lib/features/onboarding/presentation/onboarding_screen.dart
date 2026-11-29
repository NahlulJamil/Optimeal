import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../main.dart';
import '../../auth/presentation/login_screen.dart';
import '../../auth/presentation/register_screen.dart';
import 'splash_screen.dart';

/// Immutable data model for each onboarding slide.
class OnboardingSlideData {
  const OnboardingSlideData({
    required this.imageAsset,
    required this.title,
    required this.subtitle,
    required this.fallbackIcon,
    this.showOrganicCurve = true,
  });

  final String imageAsset;
  final String title;
  final String subtitle;
  final IconData fallbackIcon;
  final bool showOrganicCurve;
}

/// 4-slide Onboarding flow for Optimeal matching the HiFi Figma reference.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.onGetStarted,
    this.onLogIn,
  });

  /// Optional override callback for the "Get Started" CTA button.
  final VoidCallback? onGetStarted;

  /// Optional override callback for the "Log In" secondary button.
  final VoidCallback? onLogIn;

  static const List<OnboardingSlideData> slides = [
    OnboardingSlideData(
      imageAsset: 'assets/images/onboarding_1.png',
      title: 'Scan Groceries\nin Seconds',
      subtitle:
          'Snap a photo of your grocery haul or scan barcodes to log ingredients into your digital pantry instantly.',
      fallbackIcon: Icons.shopping_bag_outlined,
    ),
    OnboardingSlideData(
      imageAsset: 'assets/images/onboarding_2.png',
      title: 'Track Expiry\nBefore It’s Too Late',
      subtitle:
          'Monitor shelf-life estimates automatically and receive smart alerts before your fresh produce spoils.',
      fallbackIcon: Icons.kitchen_outlined,
    ),
    OnboardingSlideData(
      imageAsset: 'assets/images/onboarding_3.png',
      title: 'Stop Wasting\nGood Food & Money',
      subtitle:
          'Turn forgotten leftovers and near-expiry items into delicious meals instead of throwing them away.',
      fallbackIcon: Icons.eco_outlined,
    ),
    OnboardingSlideData(
      imageAsset: 'assets/images/onboarding_4.png',
      title: 'Cook Smarter\nwith AI Recipes',
      subtitle:
          'Get personalized eco-recipe ideas tailored to the exact ingredients waiting in your kitchen right now.',
      fallbackIcon: Icons.shopping_cart_outlined,
      showOrganicCurve: false,
    ),
  ];

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  bool get _isFinalSlide => _currentPage == OnboardingScreen.slides.length - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _skipToLastSlide() {
    _pageController.animateToPage(
      OnboardingScreen.slides.length - 1,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeInOut,
    );
  }

  void _advanceSlide() {
    if (_isFinalSlide) return;
    _pageController.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _markOnboardingComplete() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kOnboardingCompletedKey, true);
    } catch (_) {
      // Ignore storage errors so navigation is never blocked.
    }
  }

  Future<void> _handleGetStarted() async {
    await _markOnboardingComplete();
    if (!mounted) return;

    if (widget.onGetStarted != null) {
      widget.onGetStarted!();
      return;
    }

    final navigator = Navigator.of(context);
    if (Firebase.apps.isNotEmpty) {
      unawaited(
        navigator.pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const AuthGate()),
        ),
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
        ),
      );
    } else {
      unawaited(
        navigator.pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
        ),
      );
    }
  }

  Future<void> _handleLogIn() async {
    await _markOnboardingComplete();
    if (!mounted) return;

    if (widget.onLogIn != null) {
      widget.onLogIn!();
      return;
    }

    final Widget target = Firebase.apps.isNotEmpty
        ? const AuthGate()
        : const LoginScreen();
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => target),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.onboardingSurface,
        body: SafeArea(
          child: Column(
            children: [
              // Top bar: "Lewati" on Slides 1-3, hidden on Slide 4.
              SizedBox(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _isFinalSlide
                        ? const SizedBox.shrink()
                        : TextButton(
                            onPressed: _skipToLastSlide,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.onboardingTextPrimary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              textStyle: const TextStyle(
                                fontFamily: AppTextStyles.uiFont,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            child: const Text(
                              'Lewati',
                              style: TextStyle(
                                fontFamily: AppTextStyles.uiFont,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: AppColors.onboardingTextPrimary,
                              ),
                            ),
                          ),
                  ),
                ),
              ),

              // Main PageView across the 4 slides.
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: OnboardingScreen.slides.length,
                  onPageChanged: (index) {
                    setState(() => _currentPage = index);
                  },
                  itemBuilder: (context, index) {
                    final slide = OnboardingScreen.slides[index];
                    return _OnboardingSlideView(
                      slide: slide,
                      slideIndex: index,
                    );
                  },
                ),
              ),

              // Bottom section: indicators + next arrow on Slides 1-3,
              // full-width "Get Started" + "Log In" CTAs on Slide 4.
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                child: SizedBox(
                  height: 108,
                  child: _isFinalSlide
                      ? _FinalCtaActions(
                          onGetStarted: _handleGetStarted,
                          onLogIn: _handleLogIn,
                        )
                      : _SlideNavigationFooter(
                          currentIndex: _currentPage,
                          dotCount: 3,
                          onNextPressed: _advanceSlide,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingSlideView extends StatelessWidget {
  const _OnboardingSlideView({
    required this.slide,
    required this.slideIndex,
  });

  final OnboardingSlideData slide;
  final int slideIndex;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Illustration + continuous organic wave curve behind Slides 1-3.
        Expanded(
          child: ClipRect(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (slide.showOrganicCurve)
                  Positioned.fill(
                    child: CustomPaint(
                      key: ValueKey<String>('onboarding_curve_$slideIndex'),
                      painter: OnboardingRibbonPainter(
                        slideIndex: slideIndex,
                        color: AppColors.onboardingPrimary,
                        strokeWidth: 14,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 280,
                        maxHeight: 300,
                      ),
                      child: Image.asset(
                        slide.imageAsset,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (context, error, stackTrace) {
                          return _OnboardingIllustrationFallback(
                            slideIndex: slideIndex,
                            icon: slide.fallbackIcon,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Text block: Bold ~24sp Title (#1A1A1A) and ~14sp Subtitle (#757575).
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                slide.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTextStyles.uiFont,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  letterSpacing: -0.3,
                  color: AppColors.onboardingTextPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                slide.subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTextStyles.uiFont,
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  height: 1.5,
                  color: AppColors.onboardingTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bottom navigation bar for Slides 1 to 3:
/// Left side: pill active indicator (24x6, radius 4, #0B5E2E) + inactive dots
/// (6x6, #B0C4B8).
/// Right side: 44x44 circular #0B5E2E button with white `Icons.arrow_forward`.
class _SlideNavigationFooter extends StatelessWidget {
  const _SlideNavigationFooter({
    required this.currentIndex,
    required this.dotCount,
    required this.onNextPressed,
  });

  final int currentIndex;
  final int dotCount;
  final VoidCallback onNextPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List<Widget>.generate(dotCount, (index) {
                final isActive = index == currentIndex;
                return Padding(
                  padding: EdgeInsets.only(right: index < dotCount - 1 ? 6 : 0),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    width: isActive ? 24 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: isActive
                          ? AppColors.onboardingPrimary
                          : AppColors.onboardingDotInactive,
                      borderRadius: BorderRadius.circular(isActive ? 4 : 3),
                    ),
                  ),
                );
              }),
            ),
            SizedBox(
              width: 44,
              height: 44,
              child: Material(
                color: AppColors.onboardingPrimary,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('onboarding_next_button'),
                  onTap: onNextPressed,
                  child: const Center(
                    child: Icon(
                      Icons.arrow_forward,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom CTA buttons on Slide 4:
/// 1. Primary `ElevatedButton` (height 52, radius 12, background `#0B5E2E`,
///    white bold `"Get Started"`)
/// 2. Secondary `TextButton` 12px below (`#1A1A1A` medium `"Log In"`).
class _FinalCtaActions extends StatelessWidget {
  const _FinalCtaActions({
    required this.onGetStarted,
    required this.onLogIn,
  });

  final VoidCallback onGetStarted;
  final VoidCallback onLogIn;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: onGetStarted,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.onboardingPrimary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontFamily: AppTextStyles.uiFont,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text(
              'Get Started',
              style: TextStyle(
                fontFamily: AppTextStyles.uiFont,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: onLogIn,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.onboardingTextPrimary,
              minimumSize: const Size(88, 36),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontFamily: AppTextStyles.uiFont,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            child: const Text(
              'Log In',
              style: TextStyle(
                fontFamily: AppTextStyles.uiFont,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: AppColors.onboardingTextPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// CustomPainter that draws the continuous curved organic ribbon line
/// (`#0B5E2E`, strokeWidth ~14) behind the center illustration across Slides 1–3.
class OnboardingRibbonPainter extends CustomPainter {
  const OnboardingRibbonPainter({
    required this.slideIndex,
    this.color = AppColors.onboardingPrimary,
    this.strokeWidth = 14.0,
  });

  final int slideIndex;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();

    switch (slideIndex) {
      case 0:
        // Slide 1 wave: enters upper-left, loops left, sweeps behind center
        // illustration, dips on the right, and exits at y = 0.55 * h.
        path.moveTo(-0.04 * w, 0.05 * h);
        path.cubicTo(
          0.16 * w,
          0.13 * h,
          0.28 * w,
          0.23 * h,
          0.25 * w,
          0.36 * h,
        );
        path.cubicTo(
          0.22 * w,
          0.49 * h,
          0.03 * w,
          0.58 * h,
          -0.02 * w,
          0.76 * h,
        );
        path.cubicTo(
          -0.06 * w,
          0.89 * h,
          0.02 * w,
          0.96 * h,
          0.12 * w,
          0.93 * h,
        );
        path.cubicTo(
          0.26 * w,
          0.89 * h,
          0.34 * w,
          0.52 * h,
          0.50 * w,
          0.52 * h,
        );
        path.cubicTo(
          0.65 * w,
          0.52 * h,
          0.69 * w,
          0.74 * h,
          0.80 * w,
          0.74 * h,
        );
        path.cubicTo(
          0.89 * w,
          0.74 * h,
          0.95 * w,
          0.63 * h,
          1.04 * w,
          0.52 * h,
        );
      case 1:
        // Slide 2 wave: enters from left at y = 0.55 * h (connecting from
        // Slide 1), dips on the left of the fridge, arches behind the fridge,
        // and dips low on the bottom-right before exiting at y = 0.89 * h.
        path.moveTo(-0.04 * w, 0.52 * h);
        path.cubicTo(
          0.05 * w,
          0.64 * h,
          0.12 * w,
          0.72 * h,
          0.20 * w,
          0.72 * h,
        );
        path.cubicTo(
          0.31 * w,
          0.72 * h,
          0.38 * w,
          0.53 * h,
          0.50 * w,
          0.53 * h,
        );
        path.cubicTo(
          0.64 * w,
          0.53 * h,
          0.72 * w,
          0.91 * h,
          0.88 * w,
          0.91 * h,
        );
        path.cubicTo(
          0.94 * w,
          0.91 * h,
          0.98 * w,
          0.90 * h,
          1.04 * w,
          0.88 * h,
        );
      case 2:
        // Slide 3 wave: enters from left at y = 0.89 * h (connecting from
        // Slide 2), curves upward behind the center food bin, dips on the
        // right, and exits upward on the right edge.
        path.moveTo(-0.04 * w, 0.88 * h);
        path.cubicTo(
          0.02 * w,
          0.91 * h,
          0.07 * w,
          0.92 * h,
          0.12 * w,
          0.91 * h,
        );
        path.cubicTo(
          0.26 * w,
          0.88 * h,
          0.34 * w,
          0.52 * h,
          0.50 * w,
          0.52 * h,
        );
        path.cubicTo(
          0.65 * w,
          0.52 * h,
          0.69 * w,
          0.74 * h,
          0.80 * w,
          0.74 * h,
        );
        path.cubicTo(
          0.89 * w,
          0.74 * h,
          0.95 * w,
          0.63 * h,
          1.04 * w,
          0.52 * h,
        );
      default:
        return;
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant OnboardingRibbonPainter oldDelegate) {
    return oldDelegate.slideIndex != slideIndex ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Safe fallback widget when `assets/images/onboarding_<N>.png` is not yet
/// present in `assets/images/`.
class _OnboardingIllustrationFallback extends StatelessWidget {
  const _OnboardingIllustrationFallback({
    required this.slideIndex,
    required this.icon,
  });

  final int slideIndex;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      height: 240,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: slideIndex == 3
                  ? AppColors.onboardingPrimary.withValues(alpha: 0.14)
                  : const Color(0xFFEAF3EC),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x120B5E2E),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
          ),
          Container(
            width: 148,
            height: 148,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: AppColors.onboardingPrimary.withValues(alpha: 0.18),
                width: 1.5,
              ),
            ),
            child: Icon(
              icon,
              size: 72,
              color: AppColors.onboardingPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
