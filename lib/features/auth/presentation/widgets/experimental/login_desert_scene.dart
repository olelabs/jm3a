// EXPERIMENTAL — visual prototype for review only, not an approved design.
//
// A looping Lottie scene (a night tea gathering in the Sahara) shown on the
// login screen between the brand row and "Welcome back".
//
// To switch it off: set [kLoginDesertSceneEnabled] to false.
// To remove it entirely: delete this folder, `assets/experimental/`, the
// `lottie:` + `assets/experimental/login_scene/` lines in pubspec.yaml, and
// the `kLoginDesertSceneEnabled` block in login_screen.dart.
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// Master switch for the experiment. false = the login screen is exactly
/// as before (same 40 px gap, no asset loaded).
const bool kLoginDesertSceneEnabled = true;

const String kLoginDesertSceneAsset =
    'assets/experimental/login_scene/desert_gathering.json';

/// Decorative banner: never focusable, never read by screen readers, never
/// taller than ~20% of the screen, and hidden on very short screens so the
/// login controls always keep their room.
class LoginDesertScene extends StatelessWidget {
  const LoginDesertScene({super.key});

  /// Test hook: an endlessly repeating animation never lets
  /// `tester.pumpAndSettle()` finish, so test/flutter_test_config.dart turns
  /// the loop off for the whole test suite. Always true in the app.
  @visibleForTesting
  static bool debugAnimate = true;

  /// Composition is 720x320.
  static const Size compositionSize = Size(720, 320);
  static const double aspectRatio = 720 / 320;

  /// Which part of the artwork survives when the banner is wider than the
  /// artwork and some sky/sand must be cropped. y = 0.55 splits the crop
  /// about 78% from the top, 22% from the bottom, so the moon (top at y≈42)
  /// and the rug fringe (bottom at y≈306) both stay in view for as long as
  /// they physically fit.
  static const Alignment focus = Alignment(0, 0.55);

  /// Where to draw the full, undistorted composition inside a banner of
  /// [banner] size: scaled to cover the banner, then shifted per [focus].
  ///
  /// We do this ourselves instead of `Lottie(fit: BoxFit.cover,
  /// alignment: …)` because lottie 3.3.3's LottieDrawable.draw ignores the
  /// alignment's crop offset for `cover` (it always crops from the
  /// bottom/right), which cut the rug and tea set off on 360x640 phones.
  static Rect artworkRect(Size banner) {
    final scale = banner.width / compositionSize.width >
            banner.height / compositionSize.height
        ? banner.width / compositionSize.width
        : banner.height / compositionSize.height;
    final drawn = compositionSize * scale;
    return focus.inscribe(drawn, Offset.zero & banner);
  }

  /// Vertical space the login screen needs, without the scene, from the top
  /// of the safe area down to the bottom of the "Log in" button (brand row,
  /// headings, both fields, forgot-password link, button), plus a margin.
  static const double controlsBlock = 500;

  /// Height the banner gets. 0 means "don't show it". The scene only uses
  /// space that is left over, so "Log in" stays on screen without scrolling.
  static double heightFor(Size screen, EdgeInsets safe, double width) {
    // Below phone height (e.g. split-screen, landscape) the scene would
    // compete with the inline banners for room: never show it.
    if (screen.height < 640) return 0;
    final byWidth = width / aspectRatio;
    final byScreen = screen.height * 0.22;
    final spare = screen.height - safe.top - safe.bottom - controlsBlock;
    var h = byWidth;
    if (byScreen < h) h = byScreen;
    if (spare < h) h = spare;
    if (h < 96) return 0;
    return h > 200 ? 200 : h;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The login screen sits inside a SafeArea, which strips the insets
        // from MediaQuery; read the real window insets instead.
        final window = MediaQueryData.fromView(View.of(context));
        final height = heightFor(
          window.size,
          window.padding,
          constraints.maxWidth,
        );
        // Hidden: exactly the original 40 px gap, so the layout is unchanged.
        if (height == 0) return const SizedBox(height: 40);
        final art = artworkRect(Size(constraints.maxWidth, height));
        return Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 24),
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: height,
                  width: double.infinity,
                  child: DecoratedBox(
                    // Night-sky backdrop so there is no white flash while the
                    // JSON loads, and so BoxFit.cover crops look intentional.
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF0A1230),
                          Color(0xFF25356B),
                          Color(0xFF8D6447),
                        ],
                        stops: [0, 0.7, 1],
                      ),
                    ),
                    // Full artwork at its own aspect ratio (so BoxFit.fill
                    // never distorts), positioned by artworkRect; whatever
                    // overflows the banner is clipped by the ClipRRect.
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fromRect(
                          rect: art,
                          child: Lottie.asset(
                            kLoginDesertSceneAsset,
                            key: const ValueKey('login-desert-scene'),
                            fit: BoxFit.fill,
                            repeat: true,
                            // Respect the OS "reduce motion" setting.
                            animate: debugAnimate && !mq.disableAnimations,
                            frameRate: FrameRate.composition,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
