// EXPERIMENTAL — painted JMA3A desert gathering (login scene v2).
//
// Everything is drawn in a fixed "world" (x 0..1000, horizon at y 330) and
// projected through [GatheringCamera]. Far layers use a smaller share of
// the camera zoom than near ones, so the close-up reads as a real dolly
// with parallax rather than a flat image zoom.
//
// All ambient motion is a function of [t] (seconds, 0..8) built from
// periods that divide 8 s, so the loop is seamless.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'gathering_camera.dart';

const double _tau = math.pi * 2;

/// Seconds in one ambient loop.
const double kGatheringLoopSeconds = 8;

class GatheringPainter extends CustomPainter {
  GatheringPainter({
    required this.camera,
    required this.night,
    required this.t,
    required this.focus,
    required this.logo,
    this.rtl = false,
    super.repaint,
  });

  /// Right-to-left UI: the brand/switch row is mirrored, so the moon moves
  /// to the other side of the gap between them. The gathering itself is
  /// not mirrored.
  final bool rtl;

  /// World -> screen projection for this frame.
  final GatheringCamera camera;

  /// 0 = sunset (light theme), 1 = night (dark theme). Fractional while the
  /// theme cross-fades.
  final double night;

  /// Ambient clock, seconds in [0, 8).
  final double t;

  /// 0 = wide view, 1 = card close-up (already eased).
  final double focus;

  /// The real JMA3A logo (assets/images/backgrounds/jma3a_logo.png), or
  /// null while it is still decoding.
  final ui.Image? logo;

  // ── palette ──────────────────────────────────────────────────────────
  Color _c(int sunset, int nightC) =>
      Color.lerp(Color(sunset), Color(nightC), night)!;

  /// Fabric/skin colour as seen in this light: a touch of warm key light on
  /// the lit side, cool and darker on the shadow side, and a night tint.
  Color _lit(Color base, double lit) {
    final nightBase = Color.lerp(base, const Color(0xFF1C2246), 0.42 * night)!;
    final warm = Color.lerp(
      const Color(0xFFFFB46E),
      const Color(0xFFFFA04A),
      night,
    )!;
    final cool = Color.lerp(
      const Color(0xFF5A3550),
      const Color(0xFF0B1030),
      night,
    )!;
    if (lit >= 0) {
      return Color.lerp(nightBase, warm, lit * (0.18 + 0.16 * night))!;
    }
    return Color.lerp(nightBase, cool, -lit * (0.30 + 0.12 * night))!;
  }

  Paint _fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    _sky(canvas, size);
    _celestial(canvas);
    _stars(canvas);
    _clouds(canvas);
    _mountains(canvas, size);
    _dunes(canvas, size);
    _ground(canvas, size);
    _gathering(canvas);
    _closeUpVignette(canvas, size);
  }

  // ── sky ──────────────────────────────────────────────────────────────
  void _sky(Canvas canvas, Size size) {
    final horizon = camera.project(const Offset(500, 330), 0.2).dy;
    final bottom = math.max(horizon, 1.0);
    final colors = [
      _c(0xFF3E3B73, 0xFF040919),
      _c(0xFF7D5A8C, 0xFF0A1431),
      _c(0xFFD07F7C, 0xFF13224D),
      _c(0xFFF2A468, 0xFF2A3F78),
      _c(0xFFFBD08A, 0xFF3F5590),
    ];
    final shader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, bottom),
      colors,
      const [0, 0.38, 0.62, 0.84, 1],
    );
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  void _celestial(Canvas canvas) {
    // Sunset sun: low between the two back figures, sinking behind the
    // far mesas (kept clear of the brand row and the switches).
    final sunA = 1 - night;
    if (sunA > 0.01) {
      final p = camera.project(const Offset(500, 270), 0.18);
      final r = camera.size(28, 0.18);
      canvas.drawCircle(
        p,
        r * 9,
        Paint()
          ..shader = ui.Gradient.radial(
            p,
            r * 9,
            [
              const Color(0xFFFFC27A).withValues(alpha: 0.55 * sunA),
              const Color(0xFFFF9E6B).withValues(alpha: 0.18 * sunA),
              const Color(0x00FF9E6B),
            ],
            const [0, 0.4, 1],
          ),
      );
      canvas.drawCircle(
        p,
        r,
        _fill(const Color(0xFFFFE7B0).withValues(alpha: sunA)),
      );
    }
    // Night moon: above the gathering, in the open sky between the brand
    // and the switches (the only sky the form-first layout leaves).
    if (night > 0.01) {
      final p = camera.project(Offset(rtl ? 544 : 458, 244), 0.12);
      final r = camera.size(17, 0.12);
      canvas.drawCircle(
        p,
        r * 7,
        Paint()
          ..shader = ui.Gradient.radial(p, r * 7, [
            const Color(0xFFAFC2F0).withValues(alpha: 0.30 * night),
            const Color(0x00AFC2F0),
          ]),
      );
      canvas.drawCircle(
        p,
        r,
        _fill(const Color(0xFFF5F0DC).withValues(alpha: night)),
      );
      // soft maria
      final m = _fill(const Color(0xFFDCD4B8).withValues(alpha: 0.55 * night));
      canvas.drawCircle(p + Offset(-r * 0.3, -r * 0.2), r * 0.28, m);
      canvas.drawCircle(p + Offset(r * 0.35, r * 0.25), r * 0.2, m);
      canvas.drawCircle(p + Offset(-r * 0.1, r * 0.45), r * 0.14, m);
    }
  }

  static final List<(Offset, double, double)> _starField = () {
    final rnd = math.Random(7);
    return List.generate(220, (_) {
      return (
        Offset(-500 + rnd.nextDouble() * 2000, -200 + rnd.nextDouble() * 500),
        0.5 + rnd.nextDouble() * rnd.nextDouble() * 1.4,
        rnd.nextDouble(),
      );
    });
  }();

  void _stars(Canvas canvas) {
    if (night < 0.02) return;
    final paint = Paint();
    for (final (pos, r, phase) in _starField) {
      if (pos.dy > 300) continue;
      final p = camera.project(pos, 0.06);
      // Twinkle: periods of 2, 4 or 8 s so the loop stays seamless.
      final period = phase < 0.33 ? 2.0 : (phase < 0.66 ? 4.0 : 8.0);
      final tw = 0.65 + 0.35 * math.sin(_tau * (t / period + phase));
      // fade toward the horizon haze
      final haze = ((300 - pos.dy) / 90).clamp(0.0, 1.0);
      paint.color = const Color(
        0xFFFFFFFF,
      ).withValues(alpha: night * tw * haze * (0.45 + r * 0.35));
      canvas.drawCircle(p, camera.size(r, 0.06), paint);
    }
  }

  void _clouds(Canvas canvas) {
    // Long thin sunset clouds catching the light; barely-there at night.
    final a = 0.75 - 0.6 * night;
    final drift = math.sin(_tau * t / kGatheringLoopSeconds) * 4;
    for (final (x, y, w, h) in const [
      (120.0, 200.0, 360.0, 9.0),
      (520.0, 168.0, 300.0, 7.0),
      (760.0, 236.0, 260.0, 8.0),
      (-120.0, 250.0, 300.0, 7.0),
      (330.0, 262.0, 220.0, 5.0),
    ]) {
      final c = camera.project(Offset(x + drift, y), 0.16);
      final rw = camera.size(w, 0.16) / 2;
      final rh = camera.size(h, 0.16);
      final rect = Rect.fromCenter(center: c, width: rw * 2, height: rh * 2);
      canvas.drawOval(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
            _c(0xFFE9A3A8, 0xFF2A3A6E).withValues(alpha: 0.55 * a),
            _c(0xFFFFC98A, 0xFF33457A).withValues(alpha: 0.75 * a),
          ]),
      );
    }
  }

  // ── landscape ───────────────────────────────────────────────────────
  Path _ridge(List<Offset> pts, double depth, {double baseY = 1400}) {
    final path = Path();
    final first = camera.project(Offset(pts.first.dx, baseY), depth);
    path.moveTo(first.dx, first.dy);
    for (final p in pts) {
      final s = camera.project(p, depth);
      path.lineTo(s.dx, s.dy);
    }
    final last = camera.project(Offset(pts.last.dx, baseY), depth);
    path.lineTo(last.dx, last.dy);
    path.close();
    return path;
  }

  void _mountains(Canvas canvas, Size size) {
    // Far range: hazy mesas with flat tops and steep cliffs (Adrar-like).
    const far = [
      Offset(-700, 330),
      Offset(-560, 290),
      Offset(-470, 236),
      Offset(-330, 230),
      Offset(-296, 268),
      Offset(-180, 276),
      Offset(-120, 240),
      Offset(40, 234),
      Offset(74, 266),
      Offset(150, 278),
      Offset(200, 262),
      Offset(250, 258),
      Offset(276, 282),
      Offset(470, 290),
      Offset(540, 254),
      Offset(600, 232),
      Offset(770, 226),
      Offset(806, 262),
      Offset(880, 274),
      Offset(930, 244),
      Offset(1090, 238),
      Offset(1130, 280),
      Offset(1300, 290),
      Offset(1700, 330),
    ];
    final farPath = _ridge(far, 0.28);
    final farTop = camera.project(const Offset(0, 226), 0.28).dy;
    final farBottom = camera.project(const Offset(0, 330), 0.28).dy;
    canvas.drawPath(
      farPath,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, farTop), Offset(0, farBottom), [
          _c(0xFFB0708C, 0xFF27325C),
          _c(0xFFD9967F, 0xFF2E3B69),
        ]),
    );

    // Near plateau: rocky red cliffs with lit faces and talus slopes.
    const near = [
      Offset(-700, 336),
      Offset(-520, 312),
      Offset(-430, 262),
      Offset(-400, 248),
      Offset(-210, 244),
      Offset(-170, 276),
      Offset(-90, 296),
      Offset(0, 306),
      Offset(90, 314),
      Offset(180, 324),
      Offset(620, 330),
      Offset(690, 312),
      Offset(750, 276),
      Offset(784, 254),
      Offset(1000, 250),
      Offset(1030, 286),
      Offset(1100, 306),
      Offset(1250, 320),
      Offset(1700, 336),
    ];
    final nearPath = _ridge(near, 0.42);
    final nearTop = camera.project(const Offset(0, 244), 0.42).dy;
    final nearBottom = camera.project(const Offset(0, 334), 0.42).dy;
    canvas.drawPath(
      nearPath,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, nearTop),
          Offset(0, nearBottom),
          [_c(0xFF8C3F45, 0xFF1A2042), _c(0xFFB25A48, 0xFF252A4C)],
        ),
    );
    // Cliff faces turned to the sun (sunset) / moon rim (night).
    final faceColor = _c(
      0xFFE0875E,
      0xFF4A5A8E,
    ).withValues(alpha: 0.55 - 0.15 * night);
    for (final face in const [
      [
        Offset(-430, 262),
        Offset(-400, 248),
        Offset(-380, 290),
        Offset(-420, 306),
      ],
      [Offset(750, 276), Offset(784, 254), Offset(806, 290), Offset(772, 312)],
      [
        Offset(-210, 244),
        Offset(-170, 276),
        Offset(-150, 298),
        Offset(-196, 270),
      ],
      [
        Offset(1000, 250),
        Offset(1030, 286),
        Offset(1050, 304),
        Offset(1012, 280),
      ],
    ]) {
      final p = Path();
      for (var i = 0; i < face.length; i++) {
        final s = camera.project(face[i], 0.42);
        i == 0 ? p.moveTo(s.dx, s.dy) : p.lineTo(s.dx, s.dy);
      }
      p.close();
      canvas.drawPath(p, _fill(faceColor));
    }
    // Strata lines on the plateau tops.
    final strata = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = camera.size(1.2, 0.42)
      ..color = _c(0xFF6E2F3A, 0xFF12172F).withValues(alpha: 0.45);
    for (final (a, b) in const [
      (Offset(-395, 262), Offset(-215, 258)),
      (Offset(-385, 276), Offset(-200, 274)),
      (Offset(794, 268), Offset(1004, 265)),
      (Offset(808, 284), Offset(1020, 282)),
    ]) {
      canvas.drawLine(camera.project(a, 0.42), camera.project(b, 0.42), strata);
    }
  }

  void _dunes(Canvas canvas, Size size) {
    void dune(List<Offset> pts, Color lit, Color shade, double depth) {
      final path = Path();
      final s0 = camera.project(Offset(pts.first.dx, 1400), depth);
      path.moveTo(s0.dx, s0.dy);
      final first = camera.project(pts.first, depth);
      path.lineTo(first.dx, first.dy);
      for (var i = 1; i < pts.length; i++) {
        final a = camera.project(pts[i - 1], depth);
        final b = camera.project(pts[i], depth);
        final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
        path.quadraticBezierTo(a.dx, a.dy, mid.dx, mid.dy);
      }
      final last = camera.project(pts.last, depth);
      path.lineTo(last.dx, last.dy);
      final s1 = camera.project(Offset(pts.last.dx, 1400), depth);
      path.lineTo(s1.dx, s1.dy);
      path.close();
      final top = camera
          .project(Offset(0, pts.map((p) => p.dy).reduce(math.min)), depth)
          .dy;
      final bottom = camera.project(const Offset(0, 372), depth).dy;
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, bottom), [
            lit,
            shade,
          ]),
      );
    }

    dune(
      const [
        Offset(-700, 340),
        Offset(-400, 322),
        Offset(-150, 334),
        Offset(120, 318),
        Offset(330, 336),
        Offset(560, 328),
        Offset(800, 312),
        Offset(1050, 330),
        Offset(1700, 334),
      ],
      _c(0xFFE58A55, 0xFF4E4268),
      _c(0xFFB9573A, 0xFF2C2744),
      0.55,
    );
    dune(
      const [
        Offset(-700, 356),
        Offset(-300, 346),
        Offset(0, 350),
        Offset(260, 342),
        Offset(480, 352),
        Offset(760, 344),
        Offset(1000, 350),
        Offset(1700, 352),
      ],
      _c(0xFFD9744A, 0xFF433858),
      _c(0xFFC0603E, 0xFF332B48),
      0.75,
    );
    // Sun-lit ridge line on the far dune.
    final ridge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = camera.size(2, 0.55)
      ..color = _c(0xFFFFC68C, 0xFF8A93C4).withValues(alpha: 0.5);
    final r = Path();
    final a = camera.project(const Offset(560, 328), 0.55);
    final b = camera.project(const Offset(800, 312), 0.55);
    final c = camera.project(const Offset(1000, 326), 0.55);
    r.moveTo(a.dx, a.dy);
    r.quadraticBezierTo(b.dx, b.dy, c.dx, c.dy);
    canvas.drawPath(r, ridge);
  }

  void _ground(Canvas canvas, Size size) {
    final top = camera.project(const Offset(0, 360), 1).dy;
    final bottom = camera.project(const Offset(0, 640), 1).dy;
    final path = Path();
    final tl = camera.project(const Offset(-2000, 360), 1);
    final br = camera.project(const Offset(3000, 2000), 1);
    final tr = camera.project(const Offset(3000, 360), 1);
    final bl = camera.project(const Offset(-2000, 2000), 1);
    // gentle swell instead of a ruler-straight edge
    path.moveTo(tl.dx, tl.dy);
    final m1 = camera.project(const Offset(300, 352), 1);
    final m2 = camera.project(const Offset(760, 366), 1);
    path.cubicTo(m1.dx, m1.dy, m2.dx, m2.dy, tr.dx, tr.dy);
    path.lineTo(br.dx, br.dy);
    path.lineTo(bl.dx, bl.dy);
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, top),
          Offset(0, bottom),
          [
            _c(0xFFDD7F4C, 0xFF3E3352),
            _c(0xFFC4603A, 0xFF33283F),
            _c(0xFFA94C33, 0xFF261E31),
          ],
          const [0, 0.5, 1],
        ),
    );

    // Wind ripples in the sand.
    final ripple = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = camera.size(1.1, 1)
      ..color = _c(0xFFF0A070, 0xFF6A5A80).withValues(alpha: 0.45);
    for (final (x, y, w) in const [
      (80.0, 410.0, 120.0),
      (150.0, 452.0, 90.0),
      (60.0, 520.0, 150.0),
      (780.0, 420.0, 110.0),
      (850.0, 470.0, 130.0),
      (820.0, 545.0, 110.0),
      (230.0, 580.0, 120.0),
      (640.0, 585.0, 140.0),
      (900.0, 395.0, 90.0),
      (-60.0, 470.0, 120.0),
      (1040.0, 500.0, 120.0),
      (420.0, 392.0, 70.0),
    ]) {
      final a = camera.project(Offset(x, y), 1);
      final b = camera.project(Offset(x + w, y), 1);
      final c = camera.project(Offset(x + w / 2, y - 7), 1);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(c.dx, c.dy, b.dx, b.dy),
        ripple,
      );
    }

    // Warm pool of light around the gathering (brazier + lantern at night,
    // low sun bounce at sunset).
    final flicker =
        0.92 +
        0.05 * math.sin(_tau * t / 0.5) +
        0.03 * math.sin(_tau * t / (8 / 3));
    final glowC = camera.project(const Offset(470, 478), 1);
    final glowR = camera.size(300, 1);
    canvas.drawOval(
      Rect.fromCenter(center: glowC, width: glowR * 2, height: glowR * 0.9),
      Paint()
        ..shader = ui.Gradient.radial(glowC, glowR, [
          const Color(
            0xFFFFB061,
          ).withValues(alpha: (0.10 + 0.32 * night) * flicker),
          const Color(0x00FFB061),
        ]),
    );
  }

  // ── the gathering ───────────────────────────────────────────────────
  Offset _w(double x, double y) => camera.project(Offset(x, y), 1);
  double get _k => camera.size(1, 1);

  /// Bilinear point on the rug quad (u: 0 left..1 right, v: 0 back..1 front).
  Offset _rug(double u, double v) {
    const bl = Offset(372, 430), br = Offset(628, 430);
    const fl = Offset(318, 516), fr = Offset(682, 516);
    final back = Offset.lerp(bl, br, u)!;
    final front = Offset.lerp(fl, fr, u)!;
    final p = Offset.lerp(back, front, v)!;
    return _w(p.dx, p.dy);
  }

  void _gathering(Canvas canvas) {
    _shadows(canvas);
    _drawRug(canvas);

    // Back row, facing the camera across the rug.
    _frontFigure(
      canvas,
      base: const Offset(424, 428),
      scale: 1.06,
      turn: 1,
      phase: 0.0,
      kind: _Kind.whiteMelhafa,
    );
    _frontFigure(
      canvas,
      base: const Offset(578, 428),
      scale: 1.06,
      turn: -1,
      phase: 0.37,
      kind: _Kind.turbanDaraa,
    );

    _cardsOnRug(canvas);
    _teaSet(canvas);

    // Near sides, in profile, facing each other.
    _profileFigure(
      canvas,
      base: const Offset(318, 488),
      scale: 1.18,
      dir: 1,
      phase: 0.61,
      kind: _Kind.pourerDaraa,
    );
    _profileFigure(
      canvas,
      base: const Offset(684, 488),
      scale: 1.18,
      dir: -1,
      phase: 0.18,
      kind: _Kind.lightMelhafa,
    );

    _steam(canvas);
    _heroCard(canvas);
  }

  void _shadows(Canvas canvas) {
    // Sunset: long shadows thrown to the right, away from the low sun.
    // Night: short soft pools under each person.
    final sunset = 1 - night;
    final paint = Paint()
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, _k * 6);
    for (final (x, y, w) in const [
      (424.0, 428.0, 120.0),
      (578.0, 428.0, 120.0),
      (318.0, 488.0, 120.0),
      (684.0, 488.0, 120.0),
    ]) {
      final len = w * (0.55 + 1.1 * sunset);
      final c = _w(x + len * 0.35 * sunset + 6, y + 2);
      paint.color = Color.lerp(
        const Color(0xFF5A2430),
        const Color(0xFF0A0B1A),
        night,
      )!.withValues(alpha: 0.30 + 0.12 * night);
      canvas.drawOval(
        Rect.fromCenter(center: c, width: len * _k, height: 16 * _k),
        paint,
      );
    }
  }

  void _drawRug(Canvas canvas) {
    Path quad(double u0, double v0, double u1, double v1) {
      final a = _rug(u0, v0), b = _rug(u1, v0);
      final c = _rug(u1, v1), d = _rug(u0, v1);
      return Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..lineTo(d.dx, d.dy)
        ..close();
    }

    final red = _lit(const Color(0xFFA8262C), 0.4);
    final deep = _lit(const Color(0xFF5E1420), 0.2);
    final cream = _lit(const Color(0xFFF1DDB6), 0.4);
    final black = _lit(const Color(0xFF221419), 0);
    final ochre = _lit(const Color(0xFFDDA13C), 0.4);

    // thickness / edge
    canvas.drawPath(
      quad(-0.005, 0.0, 1.005, 1.03),
      _fill(Color.lerp(deep, black, 0.5)!),
    );
    canvas.drawPath(quad(0, 0, 1, 1), _fill(deep));
    canvas.drawPath(quad(0.035, 0.07, 0.965, 0.93), _fill(cream));
    canvas.drawPath(quad(0.05, 0.10, 0.95, 0.90), _fill(red));
    // border zig-zag (black triangles on cream band)
    final tri = _fill(black);
    for (var i = 0; i < 12; i++) {
      final u0 = 0.05 + i * 0.075, u1 = u0 + 0.0375, u2 = u0 + 0.075;
      for (final (vBase, vTip) in const [(0.07, 0.10), (0.93, 0.90)]) {
        final a = _rug(u0, vBase), b = _rug(u2, vBase), c = _rug(u1, vTip);
        canvas.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy)
            ..lineTo(c.dx, c.dy)
            ..close(),
          tri,
        );
      }
    }
    // central diamonds
    void diamond(double u, double v, double du, double dv, Color c) {
      final a = _rug(u, v - dv), b = _rug(u + du, v);
      final d = _rug(u, v + dv), e = _rug(u - du, v);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(d.dx, d.dy)
          ..lineTo(e.dx, e.dy)
          ..close(),
        _fill(c),
      );
    }

    for (final u in const [0.17, 0.83]) {
      diamond(u, 0.5, 0.07, 0.24, black);
      diamond(u, 0.5, 0.045, 0.15, ochre);
    }
    diamond(0.5, 0.5, 0.2, 0.34, black);
    diamond(0.5, 0.5, 0.17, 0.28, ochre);
    diamond(0.5, 0.5, 0.13, 0.21, red);
    // fringe along the front edge
    final fringe = Paint()
      ..color = cream
      ..strokeWidth = _k * 1.1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i <= 34; i++) {
      final u = i / 34;
      final a = _rug(u, 1.03);
      canvas.drawLine(a, a + Offset(0, 5 * _k), fringe);
    }
  }

  // ── cards ───────────────────────────────────────────────────────────
  /// A JMA3A card back, upright, centred on the origin, w x h.
  void _cardBack(Canvas canvas, double w, double h, {double glow = 0}) {
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      Radius.circular(w * 0.12),
    );
    if (glow > 0) {
      canvas.drawRRect(
        r.inflate(w * 0.06),
        Paint()
          ..color = const Color(0xFFFFD58A).withValues(alpha: 0.55 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.12),
      );
    }
    final navy = _lit(const Color(0xFF16245A), 0.5 + 0.5 * glow);
    canvas.drawRRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          r.outerRect.topLeft,
          r.outerRect.bottomRight,
          [Color.lerp(navy, const Color(0xFF3B4FB0), 0.35)!, navy],
        ),
    );
    canvas.drawRRect(
      r.deflate(w * 0.06),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..color = const Color(0xFFE8B65A).withValues(alpha: 0.85),
    );
    final logoSize = w * 0.62;
    final dst = Rect.fromCenter(
      center: Offset(0, -h * 0.02),
      width: logoSize,
      height: logoSize,
    );
    final img = logo;
    if (img != null) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dst,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..isAntiAlias = true,
      );
    } else {
      // Placeholder only for the frames before the PNG decodes.
      canvas.drawRRect(
        RRect.fromRectAndRadius(dst, Radius.circular(logoSize * 0.22)),
        _fill(const Color(0xFF4458E0)),
      );
    }
  }

  /// A face-up card (cream face, a few dots in the brand colours).
  void _cardFace(Canvas canvas, double w, double h, int seed) {
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      Radius.circular(w * 0.12),
    );
    canvas.drawRRect(r, _fill(_lit(const Color(0xFFF7EEDC), 0.5)));
    const dots = [
      Color(0xFF2EC08A),
      Color(0xFFE6A830),
      Color(0xFF4A5BE0),
      Color(0xFFE0507A),
    ];
    canvas.drawCircle(
      Offset(0, -h * 0.05),
      w * 0.2,
      _fill(_lit(dots[seed % 4], 0.4)),
    );
    canvas.drawCircle(
      Offset(w * 0.22, h * 0.26),
      w * 0.08,
      _fill(_lit(dots[(seed + 1) % 4], 0.4)),
    );
    canvas.drawCircle(
      Offset(-w * 0.24, -h * 0.3),
      w * 0.07,
      _fill(_lit(dots[(seed + 2) % 4], 0.4)),
    );
  }

  /// Draws [draw] as if lying flat on the rug at world [at].
  void _flat(Canvas canvas, Offset at, double angle, void Function() draw) {
    final p = _w(at.dx, at.dy);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(_k, _k * 0.36);
    canvas.rotate(angle);
    draw();
    canvas.restore();
  }

  void _cardsOnRug(Canvas canvas) {
    // Played cards, face up, in the middle.
    _flat(
      canvas,
      const Offset(540, 474),
      0.5,
      () => _cardFace(canvas, 26, 37, 0),
    );
    _flat(
      canvas,
      const Offset(556, 468),
      -0.25,
      () => _cardFace(canvas, 26, 37, 1),
    );
    _flat(
      canvas,
      const Offset(532, 464),
      0.1,
      () => _cardFace(canvas, 26, 37, 2),
    );
    // The draw pile (face down) — its top card is the hero card.
    for (var i = 0; i < 4; i++) {
      final lift = i * 1.4;
      _flat(
        canvas,
        Offset(470, 472 - lift),
        -0.12,
        () => _cardBack(canvas, 26, 37),
      );
    }
    // The pourer's hand, set down face-down while he serves tea.
    _flat(
      canvas,
      const Offset(372, 470),
      0.35,
      () => _cardBack(canvas, 24, 34),
    );
    _flat(canvas, const Offset(381, 468), 0.6, () => _cardBack(canvas, 24, 34));
    _flat(
      canvas,
      const Offset(390, 467),
      0.85,
      () => _cardBack(canvas, 24, 34),
    );
  }

  /// A fan of card backs held at [pivot] (local figure coords already set).
  void _fan(
    Canvas canvas,
    Offset pivot,
    int count,
    double spread, {
    double cardW = 16,
    double cardH = 23,
    double bob = 0,
    int bobIndex = 2,
  }) {
    for (var i = 0; i < count; i++) {
      final a = -spread / 2 + spread * i / (count - 1);
      canvas.save();
      canvas.translate(pivot.dx, pivot.dy);
      canvas.rotate(a);
      final lift = i == bobIndex ? bob : 0.0;
      canvas.translate(0, -cardH * 0.42 - lift);
      _cardBack(canvas, cardW, cardH);
      canvas.restore();
    }
  }

  void _heroCard(Canvas canvas) {
    // The top card of the pile lifts, turns upright toward the camera and
    // comes forward as the camera moves in: "you're dealt in".
    final f = focus;
    const start = Offset(470, 466.5);
    const end = GatheringCamera.heroCardRest;
    final pos = Offset.lerp(start, end, Curves.easeOut.transform(f))!;
    final arc = math.sin(f * math.pi) * -14;
    final w = 26 + (GatheringCamera.heroCardWidth - 26) * f;
    final h = w * 37 / 26;
    final squash = 0.36 + 0.64 * Curves.easeInOut.transform(f);
    final angle = -0.12 * (1 - f) + -0.07 * f;
    final p = _w(pos.dx, pos.dy + arc);
    // gentle hover once it has arrived
    final hover = f * math.sin(_tau * t / 4) * 1.2;
    canvas.save();
    canvas.translate(p.dx, p.dy + hover * _k);
    canvas.scale(_k, _k * squash);
    canvas.rotate(angle);
    _cardBack(canvas, w, h, glow: f);
    canvas.restore();
  }

  // ── tea ─────────────────────────────────────────────────────────────
  void _glass(Canvas canvas, Offset at, double s, double fill) {
    final p = _w(at.dx, at.dy);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(_k * s);
    final glass = Path()
      ..moveTo(-3.2, -9)
      ..lineTo(3.2, -9)
      ..lineTo(2.4, 0)
      ..lineTo(-2.4, 0)
      ..close();
    canvas.drawPath(
      glass,
      _fill(const Color(0xFFFFFFFF).withValues(alpha: 0.35)),
    );
    final level = -9 * fill;
    final tea = Path()
      ..moveTo(-2.4 - 0.8 * fill, level)
      ..lineTo(2.4 + 0.8 * fill, level)
      ..lineTo(2.4, 0)
      ..lineTo(-2.4, 0)
      ..close();
    canvas.drawPath(tea, _fill(_lit(const Color(0xFFB8561E), 0.6)));
    // the prized foam ("rghwa")
    canvas.drawRect(
      Rect.fromLTRB(-3.1, -9, 3.1, -6.6),
      _fill(
        _lit(
          const Color(0xFFF5E6C8),
          0.6,
        ).withValues(alpha: fill > 0.6 ? 1 : 0),
      ),
    );
    canvas.restore();
  }

  void _teaSet(Canvas canvas) {
    // brazier with coals and the kettle
    final bz = _w(384, 520);
    canvas.save();
    canvas.translate(bz.dx, bz.dy);
    canvas.scale(_k);
    final metal = _lit(const Color(0xFF4A4A52), 0.3);
    canvas.drawPath(
      Path()
        ..moveTo(-11, -12)
        ..lineTo(11, -12)
        ..lineTo(7, 0)
        ..lineTo(-7, 0)
        ..close(),
      _fill(metal),
    );
    final ember = 0.85 + 0.15 * math.sin(_tau * t / 0.5 + 1.3);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -12), width: 22, height: 6),
      _fill(
        Color.lerp(const Color(0xFFB83A12), const Color(0xFFFF8A2A), ember)!,
      ),
    );
    canvas.drawCircle(
      const Offset(0, -12),
      24,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(0, -12), 24, [
          const Color(
            0xFFFF9A3C,
          ).withValues(alpha: (0.25 + 0.4 * night) * ember),
          const Color(0x00FF9A3C),
        ]),
    );
    // kettle
    final steel = _lit(const Color(0xFFB9BCC4), 0.5);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -20), width: 18, height: 13),
      _fill(steel),
    );
    canvas.drawRect(const Rect.fromLTRB(-3, -29, 3, -25), _fill(steel));
    canvas.drawPath(
      Path()
        ..moveTo(7, -21)
        ..quadraticBezierTo(14, -24, 15, -30),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = steel,
    );
    canvas.restore();

    // round tray with glasses
    final tr = _w(424, 500);
    final tray = Rect.fromCenter(center: tr, width: 62 * _k, height: 15 * _k);
    canvas.drawOval(
      tray.translate(0, 1.5 * _k),
      _fill(_lit(const Color(0xFF6E6A6E), 0)),
    );
    canvas.drawOval(
      tray,
      Paint()
        ..shader = ui.Gradient.linear(tray.centerLeft, tray.centerRight, [
          _lit(const Color(0xFFE2E2E6), 0.6),
          _lit(const Color(0xFF9C9CA6), -0.3),
        ]),
    );
    // Glasses: the one being filled is in the pourer's hand; these wait.
    _glass(canvas, const Offset(408, 500), 1.2, 0.85);
    _glass(canvas, const Offset(422, 503), 1.2, 0.85);
    _glass(canvas, const Offset(436, 499), 1.2, 0.85);
    _glass(canvas, const Offset(448, 502), 1.2, 0.3);
    // sugar
    canvas.drawRect(
      Rect.fromCenter(center: _w(398, 497), width: 7 * _k, height: 5 * _k),
      _fill(_lit(const Color(0xFFFFFFFF), 0.4)),
    );
  }

  void _steam(Canvas canvas) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _k * 1.4
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, _k * 0.8);
    for (final (x, y, ph) in const [
      (399.0, 488.0, 0.0),
      (422.0, 488.0, 0.4),
      (436.0, 484.0, 0.7),
    ]) {
      for (var k = 0; k < 2; k++) {
        final phase = ((t / 4) + ph + k * 0.5) % 1.0;
        final base = Offset(x, y - phase * 22);
        final a = (math.sin(phase * math.pi)) * 0.45;
        paint.color = const Color(0xFFFFFFFF).withValues(alpha: a);
        final p0 = _w(base.dx, base.dy);
        final p1 = _w(base.dx + 3 * math.sin(_tau * phase), base.dy - 8);
        final p2 = _w(base.dx - 2, base.dy - 14);
        canvas.drawPath(
          Path()
            ..moveTo(p0.dx, p0.dy)
            ..quadraticBezierTo(p1.dx, p1.dy, p2.dx, p2.dy),
          paint,
        );
      }
    }
  }

  // ── people ──────────────────────────────────────────────────────────
  double _breath(double phase) => 1 + 0.012 * math.sin(_tau * (t / 4 + phase));
  double _sway(double phase, {double period = 8 / 3}) =>
      math.sin(_tau * (t / period + phase));

  /// Horizontal light gradient over [bounds]: lit on the side facing the
  /// key light (the low sun on the left at sunset, the brazier/lantern in
  /// the middle of the circle at night).
  Shader _bodyShader(
    Color base,
    Rect bounds,
    double worldX, {
    double dirSign = 1,
  }) {
    final sunsetLeft = -1.0; // sun sits left of the gathering
    final towardCentre = worldX < 500 ? 1.0 : -1.0;
    // In local (possibly mirrored) coordinates, + means "local right".
    final key = (sunsetLeft * (1 - night) + towardCentre * night) * dirSign;
    final litSide = key >= 0 ? bounds.centerRight : bounds.centerLeft;
    final darkSide = key >= 0 ? bounds.centerLeft : bounds.centerRight;
    return ui.Gradient.linear(
      darkSide,
      litSide,
      [_lit(base, -0.9), _lit(base, 0.1), _lit(base, 0.9)],
      const [0, 0.55, 1],
    );
  }

  void _face(
    Canvas canvas,
    Offset c,
    double rx,
    double ry,
    Color skin,
    double look, {
    bool smile = true,
  }) {
    // head
    canvas.drawOval(
      Rect.fromCenter(center: c, width: rx * 2, height: ry * 2),
      _fill(skin),
    );
    final ink = _fill(_lit(const Color(0xFF2A1A14), 0));
    final ex = c.dx + look * rx * 0.28;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(ex - rx * 0.36, c.dy - ry * 0.02),
        width: rx * 0.2,
        height: ry * 0.2,
      ),
      ink,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(ex + rx * 0.36, c.dy - ry * 0.02),
        width: rx * 0.2,
        height: ry * 0.2,
      ),
      ink,
    );
    final brow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rx * 0.1
      ..strokeCap = StrokeCap.round
      ..color = _lit(const Color(0xFF2A1A14), 0).withValues(alpha: 0.8);
    canvas.drawLine(
      Offset(ex - rx * 0.5, c.dy - ry * 0.24),
      Offset(ex - rx * 0.2, c.dy - ry * 0.27),
      brow,
    );
    canvas.drawLine(
      Offset(ex + rx * 0.2, c.dy - ry * 0.27),
      Offset(ex + rx * 0.5, c.dy - ry * 0.24),
      brow,
    );
    // nose shadow + mouth
    canvas.drawLine(
      Offset(ex + look * rx * 0.1, c.dy + ry * 0.05),
      Offset(ex + look * rx * 0.16, c.dy + ry * 0.28),
      Paint()
        ..strokeWidth = rx * 0.09
        ..strokeCap = StrokeCap.round
        ..color = Color.lerp(skin, const Color(0xFF3A2016), 0.35)!,
    );
    if (smile) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(ex, c.dy + ry * 0.42),
          width: rx * 0.6,
          height: ry * 0.22,
        ),
        0.2,
        math.pi - 0.4,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rx * 0.1
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF6A2A24),
      );
    }
    // cheek warmth
    canvas.drawCircle(
      Offset(ex + rx * 0.5, c.dy + ry * 0.25),
      rx * 0.18,
      _fill(const Color(0xFFE06A5A).withValues(alpha: 0.18)),
    );
    canvas.drawCircle(
      Offset(ex - rx * 0.5, c.dy + ry * 0.25),
      rx * 0.18,
      _fill(const Color(0xFFE06A5A).withValues(alpha: 0.18)),
    );
  }

  void _pattern(
    Canvas canvas,
    Path clip,
    Rect bounds,
    Color c,
    double step,
    double r,
    int seed,
  ) {
    canvas.save();
    canvas.clipPath(clip);
    final paint = _fill(c);
    final rnd = math.Random(seed);
    for (var y = bounds.top; y < bounds.bottom; y += step) {
      for (
        var x = bounds.left + (rnd.nextDouble() * step);
        x < bounds.right;
        x += step
      ) {
        canvas.drawCircle(Offset(x, y + rnd.nextDouble() * 2), r, paint);
      }
    }
    canvas.restore();
  }

  void _folds(Canvas canvas, List<List<Offset>> lines, Color c, double w) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = c;
    for (final l in lines) {
      final p = Path()..moveTo(l[0].dx, l[0].dy);
      if (l.length == 3) {
        p.quadraticBezierTo(l[1].dx, l[1].dy, l[2].dx, l[2].dy);
      } else {
        p.lineTo(l[1].dx, l[1].dy);
      }
      canvas.drawPath(p, paint);
    }
  }

  /// Back-row figure facing the camera (turned slightly toward [turn]).
  void _frontFigure(
    Canvas canvas, {
    required Offset base,
    required double scale,
    required double turn,
    required double phase,
    required _Kind kind,
  }) {
    final p = _w(base.dx, base.dy);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(_k * scale, _k * scale * _breath(phase));

    final isWoman = kind == _Kind.whiteMelhafa;
    final robeBase = isWoman
        ? const Color(0xFFF4F1EA)
        : const Color(0xFF4E9AD8);
    final skin = _lit(
      isWoman ? const Color(0xFFB57A52) : const Color(0xFF8A5638),
      0.3,
    );

    // Seated cross-legged: knees wide, the robe falling from the shoulders
    // over the arms down to the knees.
    final body = Path()
      ..moveTo(-56, 0)
      ..cubicTo(-60, -8, -56, -17, -48, -21)
      ..cubicTo(-42, -30, -36, -40, -31, -49)
      ..cubicTo(-27, -63, -24, -74, -16, -80)
      ..cubicTo(-8, -85, 8, -85, 16, -80)
      ..cubicTo(24, -74, 27, -63, 31, -49)
      ..cubicTo(36, -40, 42, -30, 48, -21)
      ..cubicTo(56, -17, 60, -8, 56, 0)
      ..close();
    final bounds = body.getBounds();
    canvas.drawPath(
      body,
      Paint()..shader = _bodyShader(robeBase, bounds, base.dx),
    );
    // lap and knees catch more light than the falling cloth
    for (final kx in const [-27.0, 27.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(kx, -12), width: 50, height: 22),
        _fill(_lit(robeBase, 0.35).withValues(alpha: 0.55)),
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(-44, -2)
        ..quadraticBezierTo(0, 6, 44, -2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _lit(robeBase, -1).withValues(alpha: 0.35),
    );

    if (isWoman) {
      // faint indigo print typical of everyday white melhafas
      _pattern(
        canvas,
        body,
        bounds,
        const Color(0xFF8FA6D8).withValues(alpha: 0.35),
        7,
        0.9,
        3,
      );
    } else {
      // daraa: deep V opening over the white shirt + gold embroidery
      final shirt = Path()
        ..moveTo(-7, -82)
        ..lineTo(7, -82)
        ..lineTo(0, -60)
        ..close();
      canvas.drawPath(shirt, _fill(_lit(const Color(0xFFF2F2EE), 0.2)));
      final gold = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = _lit(const Color(0xFFF2C14E), 0.5);
      canvas.drawPath(
        Path()
          ..moveTo(-8, -82)
          ..lineTo(0, -58)
          ..lineTo(8, -82),
        gold,
      );
      canvas.drawLine(const Offset(0, -58), const Offset(0, -30), gold);
      // the embroidered chest pocket
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(10, -70, 9, 11),
          const Radius.circular(1.5),
        ),
        gold,
      );
      canvas.drawCircle(const Offset(14.5, -64.5), 2.2, gold);
    }

    // Arms inside the wide sleeves, folding in to the hands at the chest;
    // a shadow line separates each sleeve from the body.
    for (final s in const [-1.0, 1.0]) {
      final sleeve = Path()
        ..moveTo(s * 17, -79)
        ..cubicTo(s * 30, -70, s * 36, -54, s * 32, -40)
        ..cubicTo(s * 24, -38, s * 12, -44, s * 5, -50)
        ..cubicTo(s * 8, -60, s * 12, -70, s * 17, -79)
        ..close();
      canvas.drawPath(sleeve, _fill(_lit(robeBase, s * 0.25 + 0.1)));
      canvas.drawPath(
        Path()
          ..moveTo(s * 32, -40)
          ..cubicTo(s * 24, -38, s * 12, -44, s * 5, -50),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _lit(robeBase, -1).withValues(alpha: 0.45),
      );
    }
    _folds(
      canvas,
      [
        [
          const Offset(-46, -18),
          const Offset(-38, -30),
          const Offset(-34, -44),
        ],
        [const Offset(46, -18), const Offset(38, -30), const Offset(34, -44)],
        [const Offset(-6, -24), const Offset(0, -14), const Offset(6, -24)],
      ],
      _lit(robeBase, -1).withValues(alpha: 0.4),
      1.3,
    );

    // the fan of cards, backs to us
    final bob = 2.5 * math.max(0, math.sin(_tau * (t / 8 + phase)));
    _fan(canvas, Offset(turn * 3, -50), 5, 1.15, bob: bob);
    // hands on the fan
    canvas.drawOval(
      Rect.fromCenter(center: Offset(turn * 3 - 4, -50), width: 7, height: 6),
      _fill(skin),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(turn * 3 + 4, -51), width: 7, height: 6),
      _fill(skin),
    );

    // head
    final tilt = 0.035 * _sway(phase, period: 8);
    canvas.save();
    canvas.translate(0, -86);
    canvas.rotate(tilt);
    if (isWoman) {
      // melhafa wrapped over the head, framing the face
      final hood = Path()
        ..addOval(
          Rect.fromCenter(center: const Offset(0, -12), width: 34, height: 36),
        );
      canvas.drawPath(
        hood,
        Paint()..shader = _bodyShader(robeBase, hood.getBounds(), base.dx),
      );
      _face(canvas, Offset(turn * 1.5, -11), 9.5, 11.5, skin, turn);
      // fabric edge across the forehead
      canvas.drawArc(
        Rect.fromCenter(center: Offset(turn * 1.5, -12), width: 22, height: 26),
        math.pi * 1.08,
        math.pi * 0.84,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..color = _lit(robeBase, 0.2),
      );
      // the loose end thrown over the shoulder, lifting in the breeze
      final f = _sway(phase);
      final tail = Path()
        ..moveTo(-12, -2)
        ..cubicTo(-26, 4, -36 + f * 2, 22, -44 + f * 3, 40)
        ..lineTo(-36 + f * 2, 42)
        ..cubicTo(-30, 24, -20, 10, -6, 4)
        ..close();
      canvas.drawPath(tail, _fill(_lit(robeBase, -0.35)));
    } else {
      // indigo turban; the face stays open
      final skinNeck = Rect.fromCenter(
        center: const Offset(0, 2),
        width: 9,
        height: 8,
      );
      canvas.drawRect(
        skinNeck,
        _fill(Color.lerp(skin, const Color(0xFF000000), 0.15)!),
      );
      _face(canvas, Offset(turn * 1.5, -12), 10, 12, skin, turn);
      final indigo = const Color(0xFF243A7A);
      final wrap = Path()
        ..moveTo(-13, -14)
        ..cubicTo(-15, -30, 15, -32, 13, -14)
        ..cubicTo(8, -20, -8, -20, -13, -14)
        ..close();
      canvas.drawPath(
        wrap,
        Paint()..shader = _bodyShader(indigo, wrap.getBounds(), base.dx),
      );
      _folds(
        canvas,
        [
          [const Offset(-12, -20), const Offset(0, -27), const Offset(12, -20)],
          [const Offset(-11, -24), const Offset(0, -30), const Offset(10, -25)],
        ],
        _lit(indigo, 0.8).withValues(alpha: 0.7),
        1.2,
      );
      // the turban tail falls over the shoulder and sways
      final f = _sway(phase + 0.25);
      final tail = Path()
        ..moveTo(10, -16)
        ..cubicTo(18, -6, 20 + f * 1.5, 8, 22 + f * 2.5, 22)
        ..lineTo(16 + f * 2, 23)
        ..cubicTo(15, 8, 12, -4, 6, -12)
        ..close();
      canvas.drawPath(tail, _fill(_lit(indigo, -0.2)));
      // light beard
      canvas.drawArc(
        Rect.fromCenter(center: Offset(turn * 1.5, -9), width: 18, height: 18),
        0.25,
        math.pi - 0.5,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF1E140F).withValues(alpha: 0.55),
      );
    }
    canvas.restore();
    canvas.restore();
  }

  /// Near-side figure in profile; [dir] 1 = faces right, -1 = faces left.
  void _profileFigure(
    Canvas canvas, {
    required Offset base,
    required double scale,
    required double dir,
    required double phase,
    required _Kind kind,
  }) {
    final p = _w(base.dx, base.dy);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(_k * scale * dir, _k * scale * _breath(phase));

    final isWoman = kind == _Kind.lightMelhafa;
    final robeBase = isWoman
        ? const Color(0xFF9ED8CC)
        : const Color(0xFFF3F4F6);
    final skin = _lit(
      isWoman ? const Color(0xFF6E4430) : const Color(0xFF9C6440),
      0.3,
    );

    // cross-legged body seen from the side; knees forward (+x)
    final body = Path()
      ..moveTo(-32, 0)
      ..cubicTo(-37, -14, -34, -30, -28, -44)
      ..cubicTo(-24, -60, -18, -74, -10, -82)
      ..cubicTo(-4, -86, 6, -86, 10, -80)
      ..cubicTo(16, -70, 20, -58, 22, -48)
      ..cubicTo(30, -40, 44, -30, 54, -21)
      ..cubicTo(62, -14, 64, -4, 58, 0)
      ..close();
    final bounds = body.getBounds();
    canvas.drawPath(
      body,
      Paint()..shader = _bodyShader(robeBase, bounds, base.dx, dirSign: dir),
    );
    // the near knee under the cloth
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(36, -12), width: 50, height: 22),
      _fill(_lit(robeBase, 0.35).withValues(alpha: 0.5)),
    );
    if (isWoman) {
      _pattern(
        canvas,
        body,
        bounds,
        const Color(0xFFFFFFFF).withValues(alpha: 0.5),
        8,
        1.1,
        11,
      );
    } else {
      // pale-blue embroidery along the daraa's neck opening
      canvas.drawPath(
        Path()
          ..moveTo(2, -84)
          ..quadraticBezierTo(16, -76, 20, -56),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = _lit(const Color(0xFF6FA8DC), 0.3),
      );
    }
    _folds(
      canvas,
      [
        [const Offset(-18, -4), const Offset(4, -16), const Offset(18, -26)],
        [const Offset(-26, -42), const Offset(-22, -24), const Offset(-28, -6)],
        [const Offset(-12, -70), const Offset(-8, -56), const Offset(-14, -44)],
      ],
      _lit(robeBase, -1).withValues(alpha: 0.38),
      1.3,
    );

    if (kind == _Kind.pourerDaraa) {
      _pourer(canvas, robeBase, skin, phase, base.dx, dir);
    } else {
      // forearm + fan in front of the chest, seen edge-on
      canvas.drawPath(
        Path()
          ..moveTo(4, -78)
          ..quadraticBezierTo(20, -70, 32, -60)
          ..quadraticBezierTo(24, -48, 10, -50)
          ..close(),
        _fill(_lit(robeBase, 0.2)),
      );
      canvas.save();
      canvas.translate(32, -60);
      canvas.scale(0.55, 1);
      final bob = 2.0 * math.max(0, math.sin(_tau * (t / 8 + phase)));
      _fan(canvas, Offset.zero, 4, 0.9, bob: bob, bobIndex: 1);
      canvas.restore();
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(32, -59), width: 7, height: 6),
        _fill(skin),
      );
    }

    // head
    canvas.save();
    canvas.translate(3, -86);
    canvas.rotate(0.03 * _sway(phase, period: 8));
    if (isWoman) {
      final hood = Path()
        ..addOval(
          Rect.fromCenter(center: const Offset(0, -12), width: 32, height: 35),
        );
      canvas.drawPath(
        hood,
        Paint()
          ..shader = _bodyShader(
            robeBase,
            hood.getBounds(),
            base.dx,
            dirSign: dir,
          ),
      );
      _profileHead(canvas, skin, hair: null);
      // fabric over the crown, face open
      canvas.drawPath(
        Path()
          ..moveTo(-15, -6)
          ..cubicTo(-14, -30, 12, -32, 15, -18)
          ..lineTo(9, -18)
          ..cubicTo(6, -26, -8, -24, -9, -8)
          ..close(),
        _fill(_lit(robeBase, 0.1)),
      );
      final f = _sway(phase + 0.5);
      canvas.drawPath(
        Path()
          ..moveTo(-12, -4)
          ..cubicTo(-28, 6, -36 + f * 2, 26, -40 + f * 3, 46)
          ..lineTo(-32 + f * 2, 48)
          ..cubicTo(-28, 28, -20, 12, -6, 2)
          ..close(),
        _fill(_lit(robeBase, -0.3)),
      );
    } else {
      _profileHead(canvas, skin, hair: const Color(0xFF17100C));
    }
    canvas.restore();
    canvas.restore();
  }

  void _profileHead(Canvas canvas, Color skin, {Color? hair}) {
    canvas.drawRect(
      const Rect.fromLTWH(-4, -4, 9, 8),
      _fill(Color.lerp(skin, const Color(0xFF000000), 0.15)!),
    );
    final head = Path()
      ..moveTo(-9, -6)
      ..cubicTo(-12, -22, -2, -28, 6, -26)
      ..cubicTo(12, -24, 13, -18, 13, -14)
      ..lineTo(16, -9) // nose
      ..lineTo(12.5, -7.5)
      ..cubicTo(13, -4, 11, -1, 6, 0)
      ..cubicTo(0, 1, -6, -1, -9, -6)
      ..close();
    canvas.drawPath(head, _fill(skin));
    if (hair != null) {
      final h = Path()
        ..moveTo(-10, -6)
        ..cubicTo(-14, -24, -2, -31, 8, -27)
        ..cubicTo(12, -25, 13, -21, 12, -19)
        ..cubicTo(6, -22, 0, -20, -2, -14)
        ..cubicTo(-4, -10, -6, -8, -10, -6)
        ..close();
      canvas.drawPath(h, _fill(_lit(hair, 0)));
      final curl = _fill(
        _lit(Color.lerp(hair, const Color(0xFFFFFFFF), 0.12)!, 0),
      );
      for (final c in const [
        Offset(-6, -22),
        Offset(0, -25),
        Offset(-9, -15),
        Offset(5, -25),
      ]) {
        canvas.drawCircle(c, 1.2, curl);
      }
    }
    // eye, brow, mouth
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(8.5, -14.5),
        width: 2.2,
        height: 2.4,
      ),
      _fill(const Color(0xFF22140F)),
    );
    canvas.drawLine(
      const Offset(6.5, -18.2),
      const Offset(10.5, -18),
      Paint()
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF22140F).withValues(alpha: 0.8),
    );
    canvas.drawLine(
      const Offset(9.5, -4.6),
      const Offset(12, -4.2),
      Paint()
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF6A2A24),
    );
  }

  /// The tea pourer: teapot held high, glass low, a long amber stream that
  /// runs for half the loop (pour, pause), foam building in the glass.
  void _pourer(
    Canvas canvas,
    Color robeBase,
    Color skin,
    double phase,
    double worldX,
    double dir,
  ) {
    // pour cycle: rise 0-1 s, pour 1-5 s, lower 5-6 s, rest 6-8 s
    double lift;
    if (t < 1) {
      lift = Curves.easeInOut.transform(t);
    } else if (t < 5) {
      lift = 1;
    } else if (t < 6) {
      lift = 1 - Curves.easeInOut.transform(t - 5);
    } else {
      lift = 0;
    }
    final pot = Offset(34, -96 - 24 * lift);
    final glass = const Offset(46, -56);

    // raised sleeve: the daraa's wide sleeve falls from the lifted arm
    // raised forearm, then the sleeve hanging from it in a long fold
    final elbow = Offset(18, -78 - 10 * lift);
    canvas.drawPath(
      Path()
        ..moveTo(-2, -80)
        ..quadraticBezierTo(elbow.dx - 4, elbow.dy - 6, pot.dx - 4, pot.dy + 2)
        ..lineTo(pot.dx + 2, pot.dy + 7)
        ..quadraticBezierTo(elbow.dx + 10, elbow.dy + 18, 20, -52)
        ..quadraticBezierTo(8, -60, 2, -68)
        ..close(),
      _fill(_lit(robeBase, 0.35)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(pot.dx + 2, pot.dy + 7)
        ..quadraticBezierTo(elbow.dx + 10, elbow.dy + 18, 20, -52),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = _lit(robeBase, -1).withValues(alpha: 0.4),
    );
    // lower arm to the glass
    canvas.drawPath(
      Path()
        ..moveTo(6, -76)
        ..quadraticBezierTo(30, -64, glass.dx - 2, glass.dy + 4)
        ..quadraticBezierTo(30, -50, 12, -54)
        ..close(),
      _fill(_lit(robeBase, 0.1)),
    );
    canvas.drawOval(
      Rect.fromCenter(center: pot + const Offset(-1, 4), width: 7, height: 6),
      _fill(skin),
    );
    canvas.drawOval(
      Rect.fromCenter(center: glass + const Offset(-3, 2), width: 7, height: 6),
      _fill(skin),
    );

    // teapot (pewter, bulbous, domed lid, long spout)
    final metal = _lit(const Color(0xFFCFD2DA), 0.5);
    final shade = _lit(const Color(0xFF8E929E), -0.2);
    canvas.save();
    canvas.translate(pot.dx, pot.dy);
    canvas.rotate(0.35 * lift);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(6, 0), width: 15, height: 12),
      _fill(metal),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(8, 2), width: 9, height: 6),
      _fill(shade.withValues(alpha: 0.5)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(1, -6)
        ..quadraticBezierTo(6, -14, 11, -6)
        ..close(),
      _fill(metal),
    );
    canvas.drawCircle(const Offset(6, -12), 1.5, _fill(metal));
    canvas.drawPath(
      Path()
        ..moveTo(12, 1)
        ..quadraticBezierTo(18, 0, 21, -6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = metal,
    );
    canvas.restore();

    // spout tip in local figure space
    final a = 0.35 * lift;
    final tipLocal = const Offset(21, -6);
    final tip =
        pot +
        Offset(
          tipLocal.dx * math.cos(a) - tipLocal.dy * math.sin(a),
          tipLocal.dx * math.sin(a) + tipLocal.dy * math.cos(a),
        );

    // the stream
    final pouring = t >= 1.15 && t < 5.0;
    if (pouring) {
      final fadeIn = ((t - 1.15) / 0.25).clamp(0.0, 1.0);
      final fadeOut = ((5.0 - t) / 0.2).clamp(0.0, 1.0);
      final wob = math.sin(_tau * t / 0.5) * 0.6;
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..quadraticBezierTo(
            tip.dx + 6 + wob,
            (tip.dy + glass.dy) / 2,
            glass.dx,
            glass.dy - 8,
          ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = _lit(
            const Color(0xFFC96A26),
            0.7,
          ).withValues(alpha: 0.9 * fadeIn * fadeOut),
      );
    }

    // The glass fills and foams, then is slowly poured back into the pot
    // (part of the ritual) so the loop returns to where it started.
    final fill = t < 1.15
        ? 0.15
        : t < 5
        ? 0.15 + 0.8 * ((t - 1.15) / 3.85)
        : 0.95 -
              0.8 *
                  Curves.easeInOut.transform(((t - 5.5) / 2.5).clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(glass.dx, glass.dy);
    final g = Path()
      ..moveTo(-3.2, -9)
      ..lineTo(3.2, -9)
      ..lineTo(2.4, 0)
      ..lineTo(-2.4, 0)
      ..close();
    canvas.drawPath(g, _fill(const Color(0xFFFFFFFF).withValues(alpha: 0.4)));
    final level = -9 * fill;
    canvas.drawPath(
      Path()
        ..moveTo(-2.4 - 0.8 * fill, level)
        ..lineTo(2.4 + 0.8 * fill, level)
        ..lineTo(2.4, 0)
        ..lineTo(-2.4, 0)
        ..close(),
      _fill(_lit(const Color(0xFFB8561E), 0.6)),
    );
    if (fill > 0.55) {
      canvas.drawRect(
        Rect.fromLTRB(-3.1, level, 3.1, level + 2.2),
        _fill(_lit(const Color(0xFFF5E6C8), 0.6)),
      );
    }
    canvas.restore();
  }

  void _closeUpVignette(Canvas canvas, Size size) {
    if (focus <= 0.01) return;
    final c = size.center(Offset.zero);
    final r = size.longestSide * 0.75;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          [
            const Color(0x00000000),
            const Color(0xFF000000).withValues(alpha: 0.28 * focus),
          ],
          const [0.45, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(GatheringPainter old) =>
      old.camera != camera ||
      old.night != night ||
      old.t != t ||
      old.focus != focus ||
      old.logo != logo ||
      old.rtl != rtl;
}

enum _Kind { whiteMelhafa, turbanDaraa, pourerDaraa, lightMelhafa }
