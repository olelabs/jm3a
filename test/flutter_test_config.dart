// Global test setup (runs before every test file).
//
// EXPERIMENTAL login scenes: their ambient loops never settle, which would
// make every `pumpAndSettle()` on the login screen time out. Tests see a
// still frame instead. Delete these lines together with the experiments
// (lib/features/auth/presentation/widgets/experimental/).
import 'dart:async';

import 'package:jma3a/features/auth/presentation/widgets/experimental/gathering/login_gathering_header.dart';
import 'package:jma3a/features/auth/presentation/widgets/experimental/login_desert_scene.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LoginDesertScene.debugAnimate = false;
  LoginGatheringScene.debugAnimate = false;
  await testMain();
}
