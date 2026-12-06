import 'package:flutter/widgets.dart';

import '../../../core/extensions/context_ext.dart';
import '../../games/engine/base_game_engine.dart';
import '../data/offline_game_provider.dart';

/// Localized game name for offline screens — the same keys the online
/// screens use (game_settings_sheet, room_share_card, game_rules_sheet),
/// instead of GameType.displayName, which is English-only.
String offlineGameName(BuildContext context, GameType type) => switch (type) {
  GameType.truthOrDare => context.l10n.gameNameTruthOrDare,
  GameType.neverHaveIEver => context.l10n.gameNameNeverHaveIEverFull,
  GameType.memeGame => context.l10n.gameNameMeme,
};

/// Localized message for an offline failure. Known kinds get their own
/// message; anything else (e.g. a raw exception string) gets [fallback] so
/// technical English never reaches the player.
String offlineErrorMessage(
  BuildContext context,
  OfflineErrorKind kind, {
  required String fallback,
}) => switch (kind) {
  OfflineErrorKind.hostLeft => context.l10n.offlineHostLeftGame,
  OfflineErrorKind.removedByHost => context.l10n.offlineRemovedByHost,
  OfflineErrorKind.resumeFailed => context.l10n.offlineCouldNotResume,
  OfflineErrorKind.connectionFailed => context.l10n.offlineConnectionFailed,
  OfflineErrorKind.roomFull => context.l10n.offlineRoomFull,
  OfflineErrorKind.gameInProgress => context.l10n.offlineGameAlreadyStarted,
  OfflineErrorKind.connectionLost => context.l10n.offlineLostConnectionToHost,
  OfflineErrorKind.noCards => context.l10n.offlineNoCardsInPack,
  OfflineErrorKind.other => fallback,
};
