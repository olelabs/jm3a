/// The bundled Jma3a avatar collection: 40 men and 40 women, original
/// illustrations shipped as SVG assets (assets/avatars/), so they render
/// offline, in LAN games and at every size.
///
/// A chosen collection avatar is stored in the SAME place as a builder
/// avatar — profiles.avatar_config — as `{"preset": "<id>"}`. No schema
/// change, and every surface that already renders avatar_config through
/// UserAvatar / ReactionDisplay / the profile share card picks it up.
///
/// Source of truth for the art and the descriptive catalogue (names,
/// clothing, skin tone, …): tool/avatars/ (see build.sh there).
enum AvatarCollectionGender { men, women }

class AvatarPreset {
  const AvatarPreset(this.id, this.gender);
  final String id;
  final AvatarCollectionGender gender;

  String get assetPath => AvatarCollection.assetPathFor(id);
}

abstract final class AvatarCollection {
  static const int perGender = 40;
  static const String configKey = 'preset';
  static const String assetDir = 'assets/avatars';

  static final List<AvatarPreset> men = List.unmodifiable(
    List.generate(
      perGender,
      (i) => AvatarPreset(_id('male', i + 1), AvatarCollectionGender.men),
    ),
  );

  static final List<AvatarPreset> women = List.unmodifiable(
    List.generate(
      perGender,
      (i) => AvatarPreset(_id('female', i + 1), AvatarCollectionGender.women),
    ),
  );

  static List<AvatarPreset> get all => [...men, ...women];

  static List<AvatarPreset> of(AvatarCollectionGender gender) =>
      gender == AvatarCollectionGender.men ? men : women;

  static String _id(String prefix, int n) =>
      '${prefix}_${n.toString().padLeft(3, '0')}';

  static final RegExp _idPattern = RegExp(r'^(male|female)_(\d{3})$');

  /// Only ids that are actually in the bundled collection — anything else
  /// (a typo, a newer app's id this build doesn't ship) is rejected so the
  /// caller falls back instead of asking for a missing asset.
  static bool isKnownId(String? id) {
    if (id == null) return false;
    final m = _idPattern.firstMatch(id);
    if (m == null) return false;
    final n = int.parse(m.group(2)!);
    return n >= 1 && n <= perGender;
  }

  static String assetPathFor(String id) => '$assetDir/$id.svg';

  static AvatarCollectionGender? genderOf(String id) {
    if (!isKnownId(id)) return null;
    return id.startsWith('female_')
        ? AvatarCollectionGender.women
        : AvatarCollectionGender.men;
  }

  /// The collection avatar stored in an avatar_config map, or null when the
  /// map is a builder (avataaars) config, empty, or names an unknown id.
  static String? presetIdFrom(Map<String, dynamic>? avatarConfig) {
    final v = avatarConfig?[configKey];
    return v is String && isKnownId(v) ? v : null;
  }

  /// True for ANY collection-style config, including an id this build
  /// doesn't ship (saved by a newer app version). Such a config must never
  /// be read as builder (avataaars) traits — callers fall back to the
  /// uploaded photo / initials instead.
  static bool isPresetConfig(Map<String, dynamic>? avatarConfig) =>
      avatarConfig?.containsKey(configKey) ?? false;

  static Map<String, dynamic> configFor(String id) => {configKey: id};
}
