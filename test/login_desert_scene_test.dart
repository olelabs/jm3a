// EXPERIMENTAL login scene — delete together with
// lib/features/auth/presentation/widgets/experimental/.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

import 'package:jma3a/features/auth/presentation/widgets/experimental/login_desert_scene.dart';

void main() {
  group('LoginDesertScene sizing', () {
    double h(double w, double ht, {double top = 0, double bottom = 0}) =>
        LoginDesertScene.heightFor(
          Size(w, ht),
          EdgeInsets.only(top: top, bottom: bottom),
          w - 48,
        );

    test('hidden on short screens so Log in never moves off-screen', () {
      expect(h(320, 568, top: 20), 0);
      expect(h(800, 600), 0);
    });

    test('only uses space left over after the login controls', () {
      final v = h(375, 667, top: 20);
      expect(v, greaterThanOrEqualTo(96));
      expect(v, lessThanOrEqualTo(667 - 20 - LoginDesertScene.controlsBlock));
    });

    test('follows the artwork aspect ratio on tall phones and caps at 200', () {
      expect(
        h(393, 852, top: 59, bottom: 34),
        closeTo((393 - 48) / LoginDesertScene.aspectRatio, 0.01),
      );
      expect(h(1024, 1366), 200);
    });
  });

  group('LoginDesertScene cropping', () {
    // Composition rows that must stay visible: top of the moon (y≈42) and
    // bottom of the rug fringe (y≈306), measured from rendered frames.
    const moonTop = 42.0, rugBottom = 306.0;

    /// Visible composition rows [top, bottom] for a banner on a phone of
    /// [screenW] x [screenH] logical px.
    (double, double) visibleRows(double screenW, double screenH,
        {double top = 0, double bottom = 0}) {
      final w = screenW - 48;
      final h = LoginDesertScene.heightFor(
        Size(screenW, screenH),
        EdgeInsets.only(top: top, bottom: bottom),
        w,
      );
      final r = LoginDesertScene.artworkRect(Size(w, h));
      // never distorted
      expect(r.width / r.height, closeTo(LoginDesertScene.aspectRatio, 1e-9));
      // always covers the banner (no empty bands)
      expect(r.left, lessThanOrEqualTo(0));
      expect(r.top, lessThanOrEqualTo(0));
      expect(r.right, greaterThanOrEqualTo(w - 1e-9));
      expect(r.bottom, greaterThanOrEqualTo(h - 1e-9));
      final s = r.height / 320;
      return (-r.top / s, (h - r.top) / s);
    }

    test('360x640: rug and tea set are not cut off (was the regression)', () {
      final (t, b) = visibleRows(360, 640, top: 24);
      expect(b, greaterThanOrEqualTo(rugBottom));
      expect(t, lessThanOrEqualTo(moonTop + 1));
    });

    test('375x667 and larger phones keep the whole moon-to-rug range', () {
      for (final (w, h, top, bottom) in [
        (375.0, 667.0, 20.0, 0.0),
        (393.0, 852.0, 59.0, 34.0),
        (412.0, 915.0, 32.0, 24.0),
        (430.0, 932.0, 59.0, 34.0),
      ]) {
        final (t, b) = visibleRows(w, h, top: top, bottom: bottom);
        expect(b, greaterThanOrEqualTo(rugBottom), reason: '${w}x$h');
        expect(t, lessThanOrEqualTo(moonTop), reason: '${w}x$h');
      }
    });
  });

  testWidgets('reduced motion: the scene does not animate', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    LoginDesertScene.debugAnimate = true;
    addTearDown(() => LoginDesertScene.debugAnimate = false);

    Future<bool> animates({required bool reduceMotion}) async {
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(child: LoginDesertScene()),
        ),
      ));
      return tester.widget<LottieBuilder>(find.byType(LottieBuilder)).animate!;
    }

    expect(await animates(reduceMotion: false), isTrue);
    expect(await animates(reduceMotion: true), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'the Lottie asset parses cleanly: 720x320, 8 s loop at 30 fps',
    () async {
      final bytes = await File(kLoginDesertSceneAsset).readAsBytes();
      expect(bytes.length, lessThan(200 * 1024));
      final comp = await LottieComposition.fromBytes(bytes);
      expect(comp.bounds.width, 720);
      expect(comp.bounds.height, 320);
      expect(comp.frameRate, 30);
      expect(comp.duration, const Duration(seconds: 8));
      expect(comp.warnings, isEmpty);
    },
  );
}
