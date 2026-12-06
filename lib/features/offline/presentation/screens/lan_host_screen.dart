import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:jma3a/features/offline/services/lan_service.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/extensions/context_ext.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/buttons/j_button.dart';
import '../../../../shared/widgets/cards/j_card.dart';
import '../../../games/engine/base_game_engine.dart';
import '../offline_game_name.dart';
import '../../data/offline_game_provider.dart';
import '../../domain/offline_session.dart';
import '../../services/lan_discovery.dart';
import 'offline_play_screen.dart';

// ── Host screen ───────────────────────────────────────────────────────────────

class LanHostScreen extends StatefulWidget {
  const LanHostScreen({
    super.key,
    required this.hostName,
    required this.config,
    required this.gameType,
    required this.pack,
  });

  final String hostName;
  final GameConfig config;
  final GameType gameType;
  final OfflinePack pack;

  @override
  State<LanHostScreen> createState() => _LanHostScreenState();
}

class _LanHostScreenState extends State<LanHostScreen>
    with WidgetsBindingObserver {
  bool _isStarting = false;
  bool _launched = false;
  // Captured up front: dispose() may not look up providers.
  late final OfflineGameProvider _provider;
  StreamSubscription<String?>? _netSub;

  @override
  void initState() {
    super.initState();
    _provider = context.read<OfflineGameProvider>();
    WidgetsBinding.instance.addObserver(this);
    Future.delayed(Duration.zero, () {
      if (mounted) _startHosting();
    });
    // New Wi-Fi / hotspot: re-announce on the new network.
    _netSub = LanService.instance.watchLanAddress().listen(
      (_) => _refresh(),
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _netSub?.cancel();
    // Backed out of the lobby: close the room so it stops showing up on
    // other phones and joined players are told. (Not when the game was
    // launched — this screen is then replaced by the game screen.)
    if (!_launched) _provider.leaveLan();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // iOS may withdraw the Bonjour registration while the app is in the
    // background; publish it again when the host comes back.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    context.read<OfflineGameProvider>().refreshLanAdvertising();
  }

  Future<void> _startHosting() async {
    final provider = _provider;
    await provider.startLanHost(
      gameType: widget.gameType,
      config: widget.config,
      playerNames: [widget.hostName],
      packId: widget.pack.id,
      packName: widget.pack.name,
      hostName: widget.hostName,
    );
  }

  Future<void> _launch() async {
    final provider = context.read<OfflineGameProvider>();
    setState(() => _isStarting = true);

    // Broadcast start to all clients, then navigate
    await provider.startLanGame();

    if (mounted) {
      _launched = true;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: provider,
            child: const OfflinePlayScreen(),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.offlineLanRoom)),
      body: Consumer<OfflineGameProvider>(
        builder: (ctx, game, _) {
          if (game.loadState == OfflineLoadState.error) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('❌', style: TextStyle(fontSize: 48)),
                    const SizedBox(height: 12),
                    Text(
                      offlineErrorMessage(
                        context,
                        game.errorKind,
                        fallback: context.l10n.offlineFailedToStart,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.l10n.offlineGoBack),
                    ),
                  ],
                ),
              ),
            );
          }

          final session = game.session;
          final sessionPlayers = session?.players ?? [];
          final joinedPlayers = sessionPlayers.skip(1).toList();

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Room info banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.navyBlue, AppColors.navyBlueLight],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Text('📡', style: TextStyle(fontSize: 32)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.l10n.offlineRoomBroadcasting,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              context.l10n.offlineHostsRoom(widget.hostName),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              context.l10n.offlineGameTypeAndPack(
                                offlineGameName(context, widget.gameType),
                                widget.pack.name,
                              ),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ).animate().fadeIn(),

                _AdvertiseStatusNotice(status: game.lanAdvertiseStatus),

                const SizedBox(height: 16),

                // Instructions
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.infoBlue.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.infoBlue.withOpacity(0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: AppColors.infoBlue,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.l10n.offlineOtherPlayersJoinInstructions,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.infoBlue.withOpacity(0.8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ).animate(delay: 60.ms).fadeIn(),

                const SizedBox(height: 20),

                // Players
                Row(
                  children: [
                    Text(
                      context.l10n.offlinePlayersCountDash(
                        sessionPlayers.length,
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    // Only show spinner while initially loading, not in lobby
                    if (game.loadState == OfflineLoadState.loading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // Host chip
                _PlayerChip(name: widget.hostName, isHost: true),

                // Connected peers
                ...joinedPlayers.asMap().entries.map(
                  (e) => _PlayerChip(
                    name: e.value.name,
                    isHost: false,
                    isConnected: true,
                  ).animate(delay: (e.key * 40).ms).fadeIn(),
                ),

                const Spacer(),

                JButton(
                  label: joinedPlayers.isEmpty
                      ? context.l10n.offlineStartSolo
                      : context.l10n.offlineStartGameCount(
                          sessionPlayers.length,
                        ),
                  onPressed:
                      (game.loadState == OfflineLoadState.ready ||
                          game.loadState == OfflineLoadState.lobby)
                      ? _launch
                      : null,
                  isLoading: _isStarting,
                  icon: Icons.play_arrow_rounded,
                ).animate(delay: 100.ms).fadeIn(),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Host: the room's address (for "Join by address") and a warning when
/// automatic discovery is not working.
class _AdvertiseStatusNotice extends StatelessWidget {
  const _AdvertiseStatusNotice({required this.status});
  final LanAdvertiseStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    if (s == null) return const SizedBox(height: 8);
    final warning = s.lanAddress == null
        ? context.l10n.offlineNoWifiToHost
        : (s.isFailing || !s.bonjour)
        ? context.l10n.offlineHostNotDiscoverable
        : null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.lanAddress != null)
            Row(
              children: [
                const Icon(Icons.lan_outlined, size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    // The address itself is LTR digits in every locale.
                    context.l10n.offlineHostAddressInfo(
                      '\u2066${s.lanAddress}\u2069',
                    ),
                    key: const ValueKey('lan-host-address'),
                    style: context.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          if (warning != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppColors.warningAmber,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      warning,
                      key: const ValueKey('lan-host-warning'),
                      style: context.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PlayerChip extends StatelessWidget {
  const _PlayerChip({
    required this.name,
    required this.isHost,
    this.isConnected = true,
  });
  final String name;
  final bool isHost;
  final bool isConnected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: JCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isConnected
                    ? AppColors.successGreen
                    : AppColors.warningAmber,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              name,
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (isHost)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.ownerBadge.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  context.l10n.offlineHostBadge,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ownerBadge,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Join screen ───────────────────────────────────────────────────────────────

class LanJoinScreen extends StatefulWidget {
  const LanJoinScreen({super.key, this.lan});

  /// Injected in tests; the app uses [LanService.instance].
  final LanService? lan;

  /// How long to scan before showing the "no rooms found" help.
  static const Duration noRoomsHelpDelay = Duration(seconds: 12);

  @override
  State<LanJoinScreen> createState() => _LanJoinScreenState();
}

class _LanJoinScreenState extends State<LanJoinScreen>
    with WidgetsBindingObserver {
  final _nameCtrl = TextEditingController();
  late final LanService _lan = widget.lan ?? LanService.instance;
  LanRoomDescriptor? _selectedRoom;
  List<LanRoomDescriptor> _rooms = [];
  bool _isConnecting = false;
  StreamSubscription<List<LanRoomDescriptor>>? _roomSub;
  StreamSubscription<String?>? _netSub;
  LanDiscoveryStatus? _status;
  bool _showNoRoomsHelp = false;
  Timer? _helpTimer;
  int _discoveryGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startDiscovery();
    // Wi-Fi changed (joined another network, toggled): rooms heard on the
    // old network are meaningless and the sockets may be dead.
    _netSub = _lan.watchLanAddress().listen((_) {
      if (!_isConnecting) _startDiscovery();
    }, onError: (_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // iOS suspends sockets and Bonjour browsing in the background; start
    // fresh when the player comes back.
    if (state == AppLifecycleState.resumed && !_isConnecting) {
      _startDiscovery();
    }
  }

  Future<void> _startDiscovery() async {
    final generation = ++_discoveryGeneration;
    _roomSub?.cancel();
    _helpTimer?.cancel();
    if (mounted) {
      setState(() {
        _rooms = [];
        _showNoRoomsHelp = false;
      });
    }
    final status = await _lan.startDiscovery();
    if (!mounted || generation != _discoveryGeneration) return;
    _roomSub = _lan.roomsStream.listen((rooms) {
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        if (rooms.isNotEmpty) _showNoRoomsHelp = false;
        final sel = _selectedRoom;
        if (sel != null &&
            !sel.sessionId.startsWith(_manualPrefix) &&
            !rooms.any((r) => r.sessionId == sel.sessionId)) {
          _selectedRoom = null; // the room went away
        }
      });
    });
    _helpTimer = Timer(LanJoinScreen.noRoomsHelpDelay, () {
      if (mounted && _rooms.isEmpty) setState(() => _showNoRoomsHelp = true);
    });
    setState(() => _status = status);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameCtrl.dispose();
    _roomSub?.cancel();
    _netSub?.cancel();
    _helpTimer?.cancel();
    // Stop discovery to free the port; a TCP connection made by _join stays.
    _lan.stopDiscovery();
    super.dispose();
  }

  static const _manualPrefix = 'manual:';

  Future<void> _joinByAddress() async {
    final room = await showDialog<LanRoomDescriptor>(
      context: context,
      builder: (_) => const _JoinByAddressDialog(),
    );
    if (room == null || !mounted) return;
    setState(() => _selectedRoom = room);
    if (_nameCtrl.text.trim().isNotEmpty) await _join();
  }

  Future<void> _join() async {
    if (_selectedRoom == null || _nameCtrl.text.trim().isEmpty) return;
    setState(() => _isConnecting = true);

    final provider = context.read<OfflineGameProvider>();
    final ok = await provider.connectToRoom(
      room: _selectedRoom!,
      playerId: OfflineGameProvider.lanPlayerId,
      playerName: _nameCtrl.text.trim(),
    );

    if (!mounted) return;

    if (!ok) {
      setState(() => _isConnecting = false);
      // provider.lanError carries the technical detail (English, for logs);
      // the user sees the localized message.
      context.showErrorSnackBar(context.l10n.offlineConnectionFailed);
      return;
    }

    // Wait for the host's joinAck/lobby (or a refusal).
    final completer = Completer<void>();
    void listener() {
      if (provider.isLobby || provider.isReady) {
        if (!completer.isCompleted) completer.complete();
      }
      if (provider.loadState == OfflineLoadState.error) {
        if (!completer.isCompleted) {
          completer.completeError(provider.errorKind);
        }
      }
    }

    provider.addListener(listener);

    try {
      if (provider.isLobby || provider.isReady) completer.complete();
      await completer.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw TimeoutException('No response from host'),
      );
    } on TimeoutException {
      if (mounted) {
        setState(() => _isConnecting = false);
        context.showErrorSnackBar(context.l10n.offlineHostDidNotRespond);
      }
      provider.removeListener(listener);
      await provider.leaveLanRoom();
      return;
    } catch (e) {
      if (mounted) {
        setState(() => _isConnecting = false);
        context.showErrorSnackBar(
          offlineErrorMessage(
            context,
            e is OfflineErrorKind ? e : OfflineErrorKind.other,
            fallback: context.l10n.offlineConnectionFailed,
          ),
        );
      }
      provider.removeListener(listener);
      await provider.leaveLanRoom();
      return;
    }
    provider.removeListener(listener);

    if (!mounted) return;
    setState(() => _isConnecting = false);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: const OfflinePlayScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final rooms = _rooms.where((r) => !r.isFull).toList();
    final status = _status;
    final permissionProblem =
        status != null &&
        Platform.isIOS &&
        (status.looksLikePermissionDenied || status.isFailing);

    // Inside the scrolling area so a short phone (or the keyboard) never
    // pushes the Join button off screen.
    final notices = <Widget>[
      if (permissionProblem)
        _NoticeCard(
          key: const ValueKey('lan-permission-notice'),
          icon: Icons.lock_outline_rounded,
          title: context.l10n.offlineLocalNetworkTitle,
          body: context.l10n.offlineLocalNetworkBodyIos,
          actionLabel: context.l10n.offlineOpenSettings,
          onAction: () => launchUrl(Uri.parse('app-settings:')).ignore(),
        )
      else if (status != null && status.isFailing)
        _NoticeCard(
          key: const ValueKey('lan-discovery-failed'),
          icon: Icons.wifi_off_rounded,
          title: context.l10n.offlineDiscoveryUnavailable,
          body: context.l10n.offlineNoRoomsHelpBody,
          actionLabel: context.l10n.retry,
          onAction: _startDiscovery,
        ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.offlineJoinLanRoomTitle)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: context.l10n.offlineYourName,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  hintText: context.l10n.offlineEnterNameToJoin,
                ),
                textCapitalization: TextCapitalization.words,
                maxLength: 30,
                onChanged: (_) => setState(() {}), // re-evaluate button state
              ).animate().fadeIn(),

              const SizedBox(height: 12),

              Row(
                children: [
                  Text(
                    context.l10n.offlineNearbyRooms,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (status == null || !status.isFailing)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    ),
                  const Spacer(),
                  IconButton(
                    key: const ValueKey('lan-rescan'),
                    tooltip: context.l10n.retry,
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _isConnecting ? null : _startDiscovery,
                  ),
                ],
              ),
              const SizedBox(height: 6),

              Expanded(
                child: rooms.isEmpty
                    ? SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Column(
                            children: [
                              ...notices,
                              const ExcludeSemantics(
                                child: Text(
                                  '📡',
                                  style: TextStyle(fontSize: 48),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                context.l10n.offlineScanningForRooms,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                context.l10n.offlineSameWifiHint,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (_showNoRoomsHelp && !permissionProblem) ...[
                                const SizedBox(height: 16),
                                _NoticeCard(
                                  key: const ValueKey('lan-no-rooms-help'),
                                  icon: Icons.help_outline_rounded,
                                  title: context.l10n.offlineNoRoomsHelpTitle,
                                  body: context.l10n.offlineNoRoomsHelpBody,
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        children: [
                          ...notices,
                          ...rooms.asMap().entries.map((e) {
                            final room = e.value;
                            return _RoomTile(
                              room: room,
                              selected:
                                  _selectedRoom?.sessionId == room.sessionId,
                              onTap: () => setState(() => _selectedRoom = room),
                            ).animate(delay: (e.key * 40).ms).fadeIn();
                          }),
                        ],
                      ),
              ),

              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('lan-join-by-address'),
                  onPressed: _isConnecting ? null : _joinByAddress,
                  icon: const Icon(Icons.dialpad_rounded, size: 18),
                  label: Text(context.l10n.offlineJoinByAddress),
                ),
              ),
              if (_selectedRoom != null &&
                  _selectedRoom!.sessionId.startsWith(_manualPrefix))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    _selectedRoom!.hostName,
                    style: theme.textTheme.bodySmall,
                  ),
                ),

              JButton(
                label: context.l10n.offlineJoinRoomButton,
                onPressed:
                    _selectedRoom != null &&
                        _nameCtrl.text.trim().isNotEmpty &&
                        !_isConnecting
                    ? _join
                    : null,
                isLoading: _isConnecting,
                icon: Icons.wifi_tethering_rounded,
              ).animate(delay: 60.ms).fadeIn(),
              if (_selectedRoom != null && _nameCtrl.text.trim().isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    context.l10n.offlineEnterNameAboveToJoin,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({
    required this.room,
    required this.selected,
    required this.onTap,
  });
  final LanRoomDescriptor room;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.tealGreen.withValues(alpha: 0.08)
                : theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppColors.tealGreen
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              const ExcludeSemantics(
                child: Text('📡', style: TextStyle(fontSize: 24)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.offlineHostsRoom(room.hostName),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      context.l10n.offlineRoomMeta(
                        offlineGameName(context, room.gameType),
                        room.packName,
                        room.playerCount,
                        room.maxPlayers,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.tealGreen,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = context.theme.colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningAmber.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.warningAmber.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.warningAmber),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                if (actionLabel != null && onAction != null)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: onAction,
                      child: Text(actionLabel!),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Manual fallback: type the address shown on the host's screen. Also the
/// diagnostic for "discovery fails but the network works".
class _JoinByAddressDialog extends StatefulWidget {
  const _JoinByAddressDialog();

  @override
  State<_JoinByAddressDialog> createState() => _JoinByAddressDialogState();
}

class _JoinByAddressDialogState extends State<_JoinByAddressDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = parseManualHost(_ctrl.text);
    if (parsed == null) {
      setState(() => _error = context.l10n.offlineInvalidRoomAddress);
      return;
    }
    final (address, port) = parsed;
    Navigator.pop(
      context,
      LanRoomDescriptor(
        // Placeholder: the real session, game and settings arrive in the
        // host's joinAck.
        sessionId: '${_LanJoinScreenState._manualPrefix}$address:$port',
        hostName: context.l10n.offlineManualRoomName(address),
        hostAddress: address,
        port: port,
        gameType: GameType.truthOrDare,
        playerCount: 0,
        maxPlayers: kLanMaxPlayers,
        packName: '',
        advertisedAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.offlineJoinByAddress),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.offlineManualJoinHelp),
          const SizedBox(height: 12),
          // An IP address reads left-to-right in every locale.
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              key: const ValueKey('lan-address-field'),
              controller: _ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: context.l10n.offlineRoomAddressLabel,
                hintText: context.l10n.offlineRoomAddressHint,
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('lan-address-join'),
          onPressed: _submit,
          child: Text(context.l10n.offlineJoinRoomButton),
        ),
      ],
    );
  }
}
