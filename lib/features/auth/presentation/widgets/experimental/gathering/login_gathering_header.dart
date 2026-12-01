// EXPERIMENTAL — login scene v2: a full-bleed painted desert gathering at
// the top of the login screen, with the brand and the language/theme
// switches laid over its sky.
//
// Switched by kLoginSceneVariant (../login_scene_flag.dart).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../../../core/extensions/context_ext.dart';
import '../../../../../../core/providers/app_provider.dart';
import '../../../../../../core/services/app_theme_service.dart';
import '../../../../../../core/theme/app_colors.dart';
import 'gathering_camera.dart';
import 'gathering_painter.dart';

/// The real JMA3A app mark, drawn on every card back in the scene.
const String kGatheringLogoAsset = 'assets/images/backgrounds/jma3a_logo.png';

class LoginGatheringHeader extends StatelessWidget {
  const LoginGatheringHeader({
    super.key,
    required this.focused,
    this.collapsed = false,
    this.horizontalBleed = 24,
  });

  /// True while a login field has focus: the camera moves in on the cards.
  final bool focused;

  /// The form needs the room (an inline banner is showing): fold the scene
  /// away to the compact bar so the banner and its button stay on screen.
  final bool collapsed;

  /// The page's own side padding; the painting extends past it to the
  /// screen edges (no visible frame), while the brand/switch row stays
  /// aligned with the form.
  final double horizontalBleed;

  /// Height of everything below the header up to and including the
  /// "Log in" button (welcome text, both fields, forgot-password, button)
  /// plus a small margin. The header only takes what is left, so "Log in"
  /// is always on screen without scrolling.
  static const double formBlock = 346;

  /// Brand + switches row laid over the sky.
  static const double barHeight = 56;

  /// Total header height including the status-bar inset, or 0 when the
  /// screen is too short for the scene (the compact bar is used instead).
  static double heightFor(Size screen, EdgeInsets padding) {
    if (screen.height < 540) return 0;
    final avail = screen.height - padding.bottom - formBlock;
    final cap = screen.height * 0.44;
    final h = math.min(avail, cap);
    // Need room for the bar plus a readable view of the gathering.
    if (h - padding.top - barHeight < 130) return 0;
    // Whole logical pixels: a fractional bottom edge left a 1-px seam.
    return h.floorToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final window = MediaQueryData.fromView(View.of(context));
    final height = collapsed ? 0.0 : heightFor(window.size, window.padding);
    final top = mq.padding.top;
    final reduceMotion = mq.disableAnimations;

    final child = height == 0
        ? Padding(
            key: const ValueKey('login-scene-compact'),
            padding: EdgeInsets.only(top: top + 8, bottom: 16),
            child: const _TopBar(onScene: false),
          )
        : KeyedSubtree(
            key: const ValueKey('login-scene-full'),
            child: _scene(context, height, top),
          );
    // Reduced motion: swap instantly. (A zero-duration AnimatedSize asserts
    // by finishing its animation inside its own layout pass.)
    if (reduceMotion) return child;
    return AnimatedSize(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: child,
      ),
    );
  }

  Widget _scene(BuildContext context, double height, double top) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: LayoutBuilder(
        builder: (context, c) => SizedBox(
          height: height,
          width: c.maxWidth,
          child: OverflowBox(
            minWidth: c.maxWidth + 2 * horizontalBleed,
            maxWidth: c.maxWidth + 2 * horizontalBleed,
            child: _stack(context, height, top, bg),
          ),
        ),
      ),
    );
  }

  Widget _stack(BuildContext context, double height, double top, Color bg) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            // Tapping the scene puts the keyboard away (and so returns the
            // camera to the wide view).
            onTap: () => FocusScope.of(context).unfocus(),
            behavior: HitTestBehavior.opaque,
            child: ExcludeSemantics(
              child: LoginGatheringScene(
                focused: focused,
                topBand: top + barHeight,
                bottomBand: height * 0.10,
              ),
            ),
          ),
          // Melt the scene into the page: no visible edge.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: height * 0.16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [bg.withValues(alpha: 0), bg, bg],
                    stops: const [0, 0.9, 1],
                  ),
                ),
              ),
            ),
          ),
          // Kept inside the page's own margins so it lines up with the
          // form (and stays inside this widget's hit-test bounds).
          Positioned(
            top: top,
            left: horizontalBleed,
            right: horizontalBleed,
            height: barHeight,
            child: const Padding(
              padding: EdgeInsets.only(top: 8),
              child: _TopBar(onScene: true),
            ),
          ),
        ],
      ),
    );
  }
}

/// The animated painting itself.
class LoginGatheringScene extends StatefulWidget {
  const LoginGatheringScene({
    super.key,
    required this.focused,
    required this.topBand,
    required this.bottomBand,
  });

  final bool focused;
  final double topBand;
  final double bottomBand;

  /// Test hook: the ambient loop never ends, so `pumpAndSettle()` would
  /// never return. test/flutter_test_config.dart sets this to false for the
  /// test suite; it is always true in the app.
  @visibleForTesting
  static bool debugAnimate = true;

  /// The still frame shown when motion is off (mid-pour).
  static const double stillFrameSeconds = 2.6;

  @override
  State<LoginGatheringScene> createState() => _LoginGatheringSceneState();
}

class _LoginGatheringSceneState extends State<LoginGatheringScene>
    with TickerProviderStateMixin {
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (kGatheringLoopSeconds * 1000).round()),
    value: LoginGatheringScene.stillFrameSeconds / kGatheringLoopSeconds,
  );
  late final AnimationController _camera = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    reverseDuration: const Duration(milliseconds: 1100),
  );
  late final CurvedAnimation _cameraCurve = CurvedAnimation(
    parent: _camera,
    curve: Curves.easeInOutCubic,
    reverseCurve: Curves.easeInOutCubic,
  );
  late final AnimationController _night = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  ImageStream? _logoStream;
  ImageStreamListener? _logoListener;
  ui.Image? _logo;

  bool _reduceMotion = false;
  bool _firstDeps = true;

  bool get _animate => LoginGatheringScene.debugAnimate && !_reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;

    final isNight = Theme.of(context).brightness == Brightness.dark;
    if (_firstDeps || !_animate) {
      _night.value = isNight ? 1 : 0;
    } else {
      _night.animateTo(isNight ? 1 : 0, curve: Curves.easeInOut);
    }

    if (_animate) {
      if (!_ambient.isAnimating) _ambient.repeat();
    } else {
      _ambient.stop();
      _ambient.value =
          LoginGatheringScene.stillFrameSeconds / kGatheringLoopSeconds;
    }
    _syncCamera(jump: _firstDeps);
    _resolveLogo();
    _firstDeps = false;
  }

  @override
  void didUpdateWidget(LoginGatheringScene old) {
    super.didUpdateWidget(old);
    if (old.focused != widget.focused) _syncCamera(jump: false);
  }

  void _syncCamera({required bool jump}) {
    // Reduced motion: no camera move at all, the wide view stays.
    final target = (widget.focused && !_reduceMotion) ? 1.0 : 0.0;
    if (jump || _reduceMotion) {
      _camera.value = target;
    } else if (target == 1) {
      _camera.forward();
    } else {
      _camera.reverse();
    }
  }

  void _resolveLogo() {
    final stream = const AssetImage(
      kGatheringLogoAsset,
    ).resolve(createLocalImageConfiguration(context));
    if (stream.key == _logoStream?.key) return;
    _stopLogo();
    _logoListener = ImageStreamListener(
      (info, _) {
        if (!mounted) return;
        setState(() {
          _logo?.dispose();
          _logo = info.image;
        });
      },
      onError: (_, _) {}, // keep the placeholder logo; purely decorative
    );
    _logoStream = stream..addListener(_logoListener!);
  }

  void _stopLogo() {
    if (_logoListener != null) _logoStream?.removeListener(_logoListener!);
    _logoStream = null;
    _logoListener = null;
  }

  @override
  void dispose() {
    _stopLogo();
    _logo?.dispose();
    _cameraCurve.dispose();
    _ambient.dispose();
    _camera.dispose();
    _night.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return AnimatedBuilder(
            animation: Listenable.merge([_ambient, _camera, _night]),
            builder: (context, _) {
              final focus = _cameraCurve.value;
              return CustomPaint(
                size: size,
                isComplex: true,
                painter: GatheringPainter(
                  camera: GatheringCamera.frame(
                    size,
                    topBand: widget.topBand,
                    bottomBand: widget.bottomBand,
                    focus: focus,
                  ),
                  night: _night.value,
                  t: _ambient.value * kGatheringLoopSeconds,
                  focus: focus,
                  logo: _logo,
                  rtl: Directionality.of(context) == TextDirection.rtl,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ── brand + switches ────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onScene});

  /// Laid over the painted sky (white on glass) vs. the plain page.
  final bool onScene;

  @override
  Widget build(BuildContext context) {
    final fg = onScene ? Colors.white : AppColors.navyBlue;
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.navyBlue,
            borderRadius: BorderRadius.circular(10),
            border: onScene
                ? Border.all(color: Colors.white.withValues(alpha: 0.35))
                : null,
          ),
          child: const Icon(
            Icons.groups_rounded,
            color: Colors.white,
            size: 22,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            context.l10n.appName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.titleLarge?.copyWith(
              color: onScene
                  ? Colors.white
                  : (isDarkTheme ? Colors.white : AppColors.navyBlue),
              fontWeight: FontWeight.w700,
              shadows: onScene
                  ? const [Shadow(color: Color(0x66000000), blurRadius: 8)]
                  : null,
            ),
          ),
        ),
        const Spacer(),
        LoginLanguageSwitch(onScene: onScene, foreground: fg),
        const SizedBox(width: 8),
        LoginThemeSwitch(onScene: onScene),
      ],
    );
  }
}

BoxDecoration _chip(BuildContext context, bool onScene) {
  final cs = Theme.of(context).colorScheme;
  return BoxDecoration(
    color: onScene
        ? Colors.black.withValues(alpha: 0.24)
        : cs.surfaceContainerHighest.withValues(alpha: 0.7),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(
      color: onScene
          ? Colors.white.withValues(alpha: 0.28)
          : cs.outlineVariant.withValues(alpha: 0.6),
    ),
  );
}

/// Compact language picker: EN / ع / FR. Uses the app's own persisted
/// locale (AppProvider), exactly like Settings does.
class LoginLanguageSwitch extends StatelessWidget {
  const LoginLanguageSwitch({
    super.key,
    required this.onScene,
    required this.foreground,
  });

  final bool onScene;
  final Color foreground;

  static const _locales = [Locale('en'), Locale('ar'), Locale('fr')];

  static String _short(Locale l) => switch (l.languageCode) {
    'ar' => 'ع',
    'fr' => 'FR',
    _ => 'EN',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = Localizations.localeOf(context);
    final fg = onScene ? Colors.white : Theme.of(context).colorScheme.onSurface;
    String name(Locale l) => switch (l.languageCode) {
      'ar' => l10n.languageArabic,
      'fr' => l10n.languageFrench,
      _ => l10n.languageEnglish,
    };
    return PopupMenuButton<Locale>(
      key: const ValueKey('login-language-switch'),
      tooltip: l10n.settingsLanguage,
      position: PopupMenuPosition.under,
      onSelected: (l) => context.read<AppProvider>().setLocale(l),
      itemBuilder: (_) => [
        for (final l in _locales)
          CheckedPopupMenuItem<Locale>(
            value: l,
            checked: l.languageCode == current.languageCode,
            child: Text(name(l)),
          ),
      ],
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: _chip(context, onScene),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.translate_rounded, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              _short(current),
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sun/moon toggle between the light (sunset) and dark (night) themes.
/// Persists through AppThemeService, exactly like Settings does.
class LoginThemeSwitch extends StatelessWidget {
  const LoginThemeSwitch({super.key, required this.onScene});

  final bool onScene;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = onScene ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final label = isDark ? l10n.lightMode : l10n.darkMode;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('login-theme-switch'),
            customBorder: const CircleBorder(),
            onTap: () => context.read<AppThemeService>().setThemeMode(
              isDark ? ThemeMode.light : ThemeMode.dark,
            ),
            child: Container(
              width: 36,
              height: 36,
              decoration: _chip(context, onScene),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => RotationTransition(
                  turns: Tween(begin: 0.75, end: 1.0).animate(a),
                  child: FadeTransition(opacity: a, child: c),
                ),
                child: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  key: ValueKey(isDark),
                  size: 18,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
