// EXPERIMENTAL — which decorative scene the login screen shows.
//
// Rollback: set [kLoginSceneVariant] to
//   * [LoginSceneVariant.desertBannerV1] for the previous Lottie banner
//     (login_desert_scene.dart, still in the tree, untouched), or
//   * [LoginSceneVariant.none] for the original login screen exactly as it
//     was before any experiment.
// No other change is needed for either rollback.

enum LoginSceneVariant {
  /// Original login screen, no scene.
  none,

  /// v1: rectangular Lottie banner (assets/experimental/login_scene/).
  desertBannerV1,

  /// v2: full-bleed painted desert gathering with sunset/night versions,
  /// a card close-up camera on input focus, and the language/theme
  /// switches (gathering/).
  gatheringV2,
}

const LoginSceneVariant kLoginSceneVariant = LoginSceneVariant.gatheringV2;
