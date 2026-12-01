// EXPERIMENTAL login scene v2 (painted gathering). Delete with
// lib/features/auth/presentation/widgets/experimental/gathering/.
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jma3a/core/l10n/generated/app_localizations.dart';
import 'package:jma3a/core/providers/app_provider.dart';
import 'package:jma3a/core/services/app_theme_service.dart';
import 'package:jma3a/core/storage/local_storage_service.dart';
import 'package:jma3a/features/auth/presentation/widgets/experimental/gathering/gathering_camera.dart';
import 'package:jma3a/features/auth/presentation/widgets/experimental/gathering/login_gathering_header.dart';

void main() {
  group('header height budget', () {
    double h(double w, double ht, {double top = 24, double bottom = 0}) =>
        LoginGatheringHeader.heightFor(
          Size(w, ht),
          EdgeInsets.only(top: top, bottom: bottom),
        );

    test('the Log in button always fits on screen below the scene', () {
      for (final (w, ht, top, bottom) in const [
        (320.0, 568.0, 20.0, 0.0),
        (360.0, 640.0, 24.0, 0.0),
        (375.0, 667.0, 20.0, 0.0),
        (393.0, 852.0, 59.0, 34.0),
        (430.0, 932.0, 59.0, 34.0),
      ]) {
        final v = h(w, ht, top: top, bottom: bottom);
        expect(
          v + LoginGatheringHeader.formBlock,
          lessThanOrEqualTo(ht - bottom),
          reason: '${w}x$ht',
        );
        expect(v, greaterThan(0), reason: '${w}x$ht shows the scene');
      }
    });

    test('falls back to the compact bar on very short screens', () {
      expect(h(800, 500), 0);
      expect(h(568, 320), 0); // landscape phone
    });

    test('never takes more than 44% of the screen', () {
      expect(h(1024, 1366), lessThanOrEqualTo(1366 * 0.44));
    });
  });

  group('camera', () {
    const size = Size(441, 374);
    GatheringCamera at(double f) =>
        GatheringCamera.frame(size, topBand: 115, bottomBand: 37, focus: f);

    test('wide view keeps the whole gathering inside the clear area', () {
      final c = at(0);
      final box = GatheringCamera.gatheringBox;
      final tl = c.project(box.topLeft, 1);
      final br = c.project(box.bottomRight, 1);
      expect(tl.dx, greaterThanOrEqualTo(0));
      expect(br.dx, lessThanOrEqualTo(size.width));
      expect(tl.dy, greaterThanOrEqualTo(115 - 1e-6));
      expect(br.dy, lessThanOrEqualTo(size.height - 37 + 1e-6));
    });

    test('close-up makes the logo card large and centred', () {
      final wide = at(0), close = at(1);
      final cardW = GatheringCamera.heroCardWidth;
      expect(close.size(cardW, 1), greaterThan(wide.size(cardW, 1) * 1.8));
      final p = close.project(GatheringCamera.heroCardRest, 1);
      expect(p.dx, closeTo(size.width / 2, 1));
    });

    test('the move is continuous (no jump between frames)', () {
      var prev = at(0).size(1, 1);
      for (var i = 1; i <= 50; i++) {
        final z = at(i / 50).size(1, 1);
        expect(z, greaterThanOrEqualTo(prev));
        expect(z / prev, lessThan(1.1));
        prev = z;
      }
    });
  });

  group('switches', () {
    late AppProvider app;

    setUp(() async {
      dotenv.testLoad(fileInput: '');
      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.instance.initialize();
      await AppThemeService.instance.setThemeMode(ThemeMode.light);
      app = AppProvider(localStorageService: LocalStorageService.instance);
      await app.setLocale(const Locale('en'));
    });

    // The switches persist through SharedPreferences before notifying:
    // let that real async work finish, then rebuild.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> pump(WidgetTester tester, {bool reduceMotion = false}) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppThemeService>.value(
              value: AppThemeService.instance,
            ),
            ChangeNotifierProvider<AppProvider>.value(value: app),
          ],
          child: Builder(
            builder: (context) {
              final ts = context.watch<AppThemeService>();
              return MaterialApp(
                theme: ts.lightTheme(),
                darkTheme: ts.darkTheme(),
                themeMode: ts.themeMode,
                locale: context.watch<AppProvider>().locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(disableAnimations: reduceMotion),
                  child: child!,
                ),
                home: const Scaffold(
                  body: SingleChildScrollView(
                    child: LoginGatheringHeader(focused: false),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('theme switch flips and persists the app theme', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('login-theme-switch')));
      await settle(tester);
      expect(AppThemeService.instance.themeMode, ThemeMode.dark);
      await tester.tap(find.byKey(const ValueKey('login-theme-switch')));
      await settle(tester);
      expect(AppThemeService.instance.themeMode, ThemeMode.light);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('language switch offers EN / AR / FR and sets the locale', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('login-language-switch')));
      await settle(tester);
      expect(find.byType(CheckedPopupMenuItem<Locale>), findsNWidgets(3));
      await tester.tap(find.text('العربية').last);
      await settle(tester);
      expect(app.locale.languageCode, 'ar');
      expect(find.text('ع'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('scene is hidden from screen readers; reduced motion builds', (
      tester,
    ) async {
      await pump(tester, reduceMotion: true);
      expect(tester.takeException(), isNull);
      final scene = find.byType(LoginGatheringScene);
      expect(scene, findsOneWidget);
      expect(
        find.ancestor(of: scene, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      await tester.pumpWidget(const SizedBox());
    });
  });
}
