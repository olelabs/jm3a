import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../data/avatar_collection.dart';

/// Draws one bundled collection avatar on a soft, theme-aware backdrop.
/// The art itself is transparent, so the backdrop is what fills the circle
/// in UserAvatar, reactions, the picker grid and the share card.
class CollectionAvatarImage extends StatelessWidget {
  const CollectionAvatarImage({
    super.key,
    required this.presetId,
    required this.size,
    this.fallback,
  });

  final String presetId;
  final double size;

  /// Shown while the asset loads (one frame at most for a bundled asset).
  final Widget? fallback;

  static Color backdropColor(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Color.alphaBlend(
      cs.primary.withValues(alpha: 0.10),
      cs.surfaceContainerHighest,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      color: backdropColor(context),
      child: SvgPicture.asset(
        AvatarCollection.assetPathFor(presetId),
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholderBuilder: fallback == null ? null : (_) => fallback!,
        excludeFromSemantics: true,
      ),
    );
  }
}
