// EXPERIMENTAL — camera for the painted login gathering (scene v2).
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Projects scene "world" coordinates (x 0..1000, horizon y≈330) onto the
/// header. [zoom] is the extra close-up factor on top of the wide framing;
/// a layer at depth d (0 = sky, 1 = the gathering) receives zoom^d, which
/// gives a multiplane dolly with natural parallax.
@immutable
class GatheringCamera {
  const GatheringCamera({
    required this.scale,
    required this.center,
    required this.anchor,
    required this.zoom,
  });

  final double scale;
  final Offset center;
  final Offset anchor;
  final double zoom;

  /// The whole gathering (four people, rug, tea, cards) in world units.
  static const Rect gatheringBox = Rect.fromLTRB(262, 296, 740, 530);

  /// Where the dealt card settles in the close-up, and its height there.
  static const Offset heroCardRest = Offset(500, 404);
  static const double heroCardWidth = 42;
  static const double heroCardHeight = heroCardWidth * 37 / 26;

  /// Frames the shot for a header of [size]. [topBand] is the strip kept
  /// clear for the status bar and the brand/controls row; [bottomBand] is
  /// the fade into the page. [focus] (0..1, already eased) blends the wide
  /// view into the card close-up.
  static GatheringCamera frame(
    Size size, {
    required double topBand,
    required double bottomBand,
    required double focus,
  }) {
    final avail = Rect.fromLTRB(
      12,
      topBand,
      size.width - 12,
      math.max(topBand + 1, size.height - bottomBand),
    );
    final s = math.min(
      avail.width / gatheringBox.width,
      avail.height / gatheringBox.height,
    );
    final closeZoom = closeUpZoom(avail.height, s);
    final f = focus.clamp(0.0, 1.0);
    return GatheringCamera(
      scale: s,
      center: Offset.lerp(gatheringBox.center, heroCardRest, f)!,
      anchor: avail.center,
      zoom: math.exp(math.log(closeZoom) * f),
    );
  }

  /// Close-up zoom: the dealt card fills ~60% of the clear area's height.
  static double closeUpZoom(double availHeight, double wideScale) =>
      ((availHeight * 0.6) / (heroCardHeight * wideScale)).clamp(1.8, 3.6);

  Offset project(Offset world, double depth) {
    final z = scale * math.pow(zoom, depth);
    return anchor + (world - center) * z;
  }

  double size(double v, double depth) => v * scale * math.pow(zoom, depth);

  @override
  bool operator ==(Object other) =>
      other is GatheringCamera &&
      other.scale == scale &&
      other.center == center &&
      other.anchor == anchor &&
      other.zoom == zoom;

  @override
  int get hashCode => Object.hash(scale, center, anchor, zoom);
}
