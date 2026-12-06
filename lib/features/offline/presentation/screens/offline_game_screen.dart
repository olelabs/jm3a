
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/extensions/context_ext.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/router/route_names.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/cards/j_card.dart';
import '../../data/offline_game_provider.dart';
import '../../data/offline_repository.dart';
import '../../domain/offline_session.dart';
import 'offline_setup_screen.dart';
import 'offline_play_screen.dart';
import 'lan_host_screen.dart';
import 'lan_join_screen.dart';

class OfflineGameScreen extends StatefulWidget {
  const OfflineGameScreen({super.key});

  @override
  State<OfflineGameScreen> createState() => _OfflineGameScreenState();
}

class _OfflineGameScreenState extends State<OfflineGameScreen> {
  late final OfflineGameProvider _provider;
  OfflineSession? _resumable;
  int _packCount = 0;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _provider = OfflineGameProvider(repository: OfflineRepository.instance);
    _checkState();
  }

  @override
  void dispose() {
    _provider.dispose();
    super.dispose();
  }

  Future<void> _checkState() async {
    try {
      final results = await Future.wait([
        OfflineRepository.instance.getActiveSession(),
        OfflineRepository.instance.getAvailablePackCount(),
      ]);
      var resumable = results[0] as OfflineSession?;
      // Only Pass & Play can be resumed; a LAN game left behind by a killed
      // app needs the other phones and is closed instead.
      if (resumable != null && resumable.mode == OfflineMode.lan) {
        await OfflineRepository.instance.endSession(resumable.id);
        resumable = null;
      }
      if (mounted) {
        setState(() {
          _resumable = resumable;
          _packCount = results[1] as int;
          _checking = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _exitGuestMode() {
    context.read<AuthProvider>().exitGuestMode();
    context.go(RouteNames.authPasswordLogin);
  }

  // ── Navigation helpers ────────────────────────────────────────────────────

  void _goToSetup(OfflineMode mode) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: _provider,
          child: OfflineSetupScreen(mode: mode),
        ),
      ),
    ).then((_) => _refreshAfterReturn());
  }

  /// Back on the menu: the game just played may have ended (or a LAN room
  /// was closed), so the "Resume" card must not offer it any more.
  void _refreshAfterReturn() {
    if (mounted) _checkState();
  }

  Future<void> _resumeSession() async {
    final ok = await _provider.resumeActiveSession();
    if (!mounted) return;
    if (ok) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: _provider,
            child: const OfflinePlayScreen(),
          ),
        ),
      ).then((_) => _refreshAfterReturn());
    } else {
      context.showErrorSnackBar(context.l10n.offlineCouldNotResume);
    }
  }

  void _showLanOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _LanSheet(
        canHost: _packCount > 0,
        onHost: () => _goToSetup(OfflineMode.lan),
        onJoin: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChangeNotifierProvider.value(
              value: _provider,
              child: const LanJoinScreen(),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    // Offline games are local: they are reachable and playable whether or
    // not the device has internet. A guest arrives here from Login; a
    // signed-in user from the Rooms screen.
    final isGuest = context.watch<AuthProvider>().isGuest;

    return ChangeNotifierProvider.value(
      value: _provider,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.offlinePlayTitle),
          actions: const [_LocalPlayBadge(), SizedBox(width: 8)],
        ),
        body: _checking
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Pack banner
                    _PacksBanner(packCount: _packCount, isGuest: isGuest),
                    const SizedBox(height: 20),

                    // Resume card
                    if (_resumable != null) ...[
                      _ResumeCard(
                        session: _resumable!,
                        onResume: _resumeSession,
                        onDiscard: () {
                          // End it in the local DB too, or the card comes
                          // back the next time this menu opens.
                          final id = _resumable!.id;
                          OfflineRepository.instance.endSession(id).ignore();
                          _provider.reset();
                          setState(() => _resumable = null);
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Mode label
                    Text(
                      context.l10n.offlineChooseMode,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Pass & Play
                    _ModeCard(
                      emoji: '📱',
                      title: context.l10n.offlinePassAndPlay,
                      subtitle: context.l10n.offlinePassAndPlaySubtitle,
                      color: AppColors.navyBlue,
                      isEnabled: _packCount > 0,
                      onTap: () => _goToSetup(OfflineMode.passAndPlay),
                    ),

                    const SizedBox(height: 12),

                    // LAN
                    _ModeCard(
                      emoji: '📡',
                      title: context.l10n.offlineLanMultiplayer,
                      subtitle: context.l10n.offlineLanSubtitle,
                      color: AppColors.tealGreen,
                      isEnabled:
                          true, // Always enabled — join doesn't need packs
                      onTap: _showLanOptions,
                    ),

                    if (_packCount == 0) ...[
                      const SizedBox(height: 20),
                      _NoPacksNotice(onSignIn: isGuest ? _exitGuestMode : null),
                    ],

                    const SizedBox(height: 24),
                    _InfoBox(),
                  ],
                ),
              ),
      ),
    );
  }
}

// ── Local play badge ──────────────────────────────────────────────────────────
// Marks these games as local (device / same Wi-Fi), as opposed to online
// rooms. Deliberately NOT a connectivity indicator: offline games work the
// same with or without internet (the app-wide banner already reports
// connectivity).
class _LocalPlayBadge extends StatelessWidget {
  const _LocalPlayBadge();

  @override
  Widget build(BuildContext context) {
    const color = AppColors.tealGreen;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.phonelink_rounded, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            context.l10n.offlineLocalPlayBadge,
            style: context.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pack availability banner ──────────────────────────────────────────────────

class _PacksBanner extends StatelessWidget {
  const _PacksBanner({required this.packCount, required this.isGuest});
  final int packCount;
  final bool isGuest;

  @override
  Widget build(BuildContext context) {
    final hasAny = packCount > 0;
    final color = hasAny ? AppColors.successGreen : AppColors.warningAmber;
    final icon = hasAny ? Icons.offline_pin_rounded : Icons.cloud_off_rounded;
    final l10n = context.l10n;
    final text = hasAny
        ? l10n.offlinePacksAvailable(packCount)
        : (isGuest ? l10n.offlineNoPacksGuest : l10n.offlineNoPacksSignedIn);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Resume card ───────────────────────────────────────────────────────────────

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.session,
    required this.onResume,
    required this.onDiscard,
  });
  final OfflineSession session;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.infoBlue.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🔄', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Text(
                context.l10n.offlineResumeGame,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.infoBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.offlinePackPlayersCount(session.packName, session.players.length),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onDiscard,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(context.l10n.offlineDiscard),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.tonal(
                  onPressed: onResume,
                  child: Text(context.l10n.offlineResume),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Mode card ─────────────────────────────────────────────────────────────────

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.isEnabled,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final Color color;
  final bool isEnabled;
  final VoidCallback onTap;

  // Same structure as the Rooms screen's RoomCard: a theme-aware JCard with
  // a tinted 48×48 emoji tile, a bold titleSmall line and a muted
  // bodySmall line — so offline and online games read as one design.
  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Opacity(
      opacity: isEnabled ? 1.0 : 0.55,
      child: JCard(
        onTap: isEnabled
            ? onTap
            : () => context.showSnackBar(context.l10n.offlineDownloadPacksFirst),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(emoji, style: const TextStyle(fontSize: 24)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

// ── LAN bottom sheet ──────────────────────────────────────────────────────────

class _LanSheet extends StatelessWidget {
  const _LanSheet({
    required this.onHost,
    required this.onJoin,
    required this.canHost,
  });
  final VoidCallback onHost;
  final VoidCallback onJoin;
  final bool canHost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            context.l10n.offlineLanMultiplayer,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: canHost ? AppColors.navyBlue : Colors.grey,
              child: const Text('📡', style: TextStyle(fontSize: 18)),
            ),
            title: Text(context.l10n.offlineHostRoom),
            subtitle: Text(
              canHost
                  ? context.l10n.offlineCreateLanRoomHint
                  : context.l10n.offlineDownloadPackFirst,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            enabled: canHost,
            onTap: canHost
                ? () {
                    Navigator.pop(context);
                    onHost();
                  }
                : null,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppColors.tealGreen,
              child: Text('🔍', style: TextStyle(fontSize: 18)),
            ),
            title: Text(context.l10n.offlineJoinRoom),
            subtitle: Text(context.l10n.offlineFindNearbyLanRooms),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              Navigator.pop(context);
              onJoin();
            },
          ),
        ],
      ),
    );
  }
}

// ── No packs notice ───────────────────────────────────────────────────────────

class _NoPacksNotice extends StatelessWidget {
  const _NoPacksNotice({required this.onSignIn});

  /// Guests only (leaves guest mode for sign-in). Null for signed-in users,
  /// who download packs from the Packs tab instead.
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.infoBlue.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.infoBlue.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AppColors.infoBlue,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              onSignIn != null
                  ? context.l10n.offlineSignInToDownload
                  : context.l10n.offlineNoPacksSignedIn,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.infoBlue.withOpacity(0.9),
              ),
            ),
          ),
          if (onSignIn != null)
            TextButton(
              onPressed: onSignIn,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.infoBlue,
                visualDensity: VisualDensity.compact,
              ),
              child: Text(context.l10n.signIn),
            ),
        ],
      ),
    );
  }
}

// ── Info box ──────────────────────────────────────────────────────────────────

class _InfoBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.offlineHowItWorks,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          _Bullet(context.l10n.offlineBulletPassPlay),
          _Bullet(context.l10n.offlineBulletLan),
          _Bullet(context.l10n.offlineBulletDownloadedPacks),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('•  ', style: TextStyle(fontSize: 12)),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );
}
