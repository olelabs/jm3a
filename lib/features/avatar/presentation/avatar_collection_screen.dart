import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/extensions/context_ext.dart';
import '../../../core/providers/auth_provider.dart';
import '../data/avatar_collection.dart';
import 'avatar_creator_screen.dart';
import 'collection_avatar_image.dart';

/// Pick a bundled collection avatar: Men / Women tabs, a grid, a large
/// preview of the current choice and one confirm button. Saving goes
/// through AvatarService.savePreset (same profiles.avatar_config column
/// and 24h cooldown as the avatar builder).
class AvatarCollectionScreen extends StatefulWidget {
  const AvatarCollectionScreen({super.key});

  @override
  State<AvatarCollectionScreen> createState() => _AvatarCollectionScreenState();
}

class _AvatarCollectionScreenState extends State<AvatarCollectionScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String? _savedId;
  String? _selectedId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _savedId =
        AvatarService.instance.presetId ??
        AvatarCollection.presetIdFrom(
          context.read<AuthProvider>().currentUser?.avatarConfig,
        );
    _selectedId = _savedId;
    final startOnWomen =
        _savedId != null &&
        AvatarCollection.genderOf(_savedId!) == AvatarCollectionGender.women;
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: startOnWomen ? 1 : 0,
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final id = _selectedId;
    if (id == null || _saving) return;
    final l10n = context.l10n;
    final remaining = AvatarService.instance.cooldownRemaining;
    if (remaining != null) {
      _snack(
        l10n.avatarUpdateCooldownNotice(
          remaining.inHours,
          remaining.inMinutes % 60,
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final ok = await AvatarService.instance.savePreset(id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      _snack(l10n.avatarSaveFailed);
      return;
    }
    // Every other screen reads the avatar from AuthProvider.currentUser.
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    if (user != null) {
      auth.updateCurrentUser(
        user.copyWith(avatarConfig: AvatarCollection.configFor(id)),
      );
    }
    setState(() => _savedId = id);
    _snack(l10n.avatarSaved);
    Navigator.of(context).maybePop();
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.fixed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final canConfirm = _selectedId != null && _selectedId != _savedId;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.avatarCollectionTitle),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.avatarCollectionMen),
            Tab(text: l10n.avatarCollectionWomen),
          ],
        ),
      ),
      body: Column(
        children: [
          _Preview(selectedId: _selectedId),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                for (final g in AvatarCollectionGender.values)
                  _Grid(
                    key: PageStorageKey('avatar-grid-${g.name}'),
                    presets: AvatarCollection.of(g),
                    selectedId: _selectedId,
                    savedId: _savedId,
                    onPick: (id) => setState(() => _selectedId = id),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton(
          key: const Key('avatar-collection-confirm'),
          onPressed: canConfirm && !_saving ? _confirm : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : Text(l10n.avatarCollectionConfirm),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.selectedId});
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const size = 112.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Container(
            key: ValueKey(selectedId),
            width: size + 8,
            height: size + 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: cs.primary, width: 4),
            ),
            child: ClipOval(
              child: selectedId == null
                  ? ColoredBox(
                      color: CollectionAvatarImage.backdropColor(context),
                      child: Icon(
                        Icons.person_rounded,
                        size: size * 0.55,
                        color: cs.onSurfaceVariant,
                      ),
                    )
                  : CollectionAvatarImage(presetId: selectedId!, size: size),
            ),
          ),
        ),
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({
    super.key,
    required this.presets,
    required this.selectedId,
    required this.savedId,
    required this.onPick,
  });

  final List<AvatarPreset> presets;
  final String? selectedId;
  final String? savedId;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 96,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
      ),
      itemCount: presets.length,
      itemBuilder: (context, i) {
        final p = presets[i];
        return _Tile(
          key: Key('avatar-tile-${p.id}'),
          preset: p,
          number: i + 1,
          selected: p.id == selectedId,
          current: p.id == savedId,
          onTap: () => onPick(p.id),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.preset,
    required this.number,
    required this.selected,
    required this.current,
    required this.onTap,
  });

  final AvatarPreset preset;
  final int number;
  final bool selected;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Semantics(
      button: true,
      selected: selected,
      label: l10n.avatarCollectionItemLabel(number),
      value: current ? l10n.avatarCollectionCurrent : null,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: LayoutBuilder(
          builder: (context, c) {
            final d = c.biggest.shortestSide;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: d,
                  height: d,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? cs.primary : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: ClipOval(
                    child: CollectionAvatarImage(
                      presetId: preset.id,
                      size: d - 12,
                    ),
                  ),
                ),
                if (selected)
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: cs.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: cs.surface, width: 2),
                      ),
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: cs.onPrimary,
                      ),
                    ),
                  )
                else if (current)
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: cs.secondaryContainer,
                        shape: BoxShape.circle,
                        border: Border.all(color: cs.surface, width: 2),
                      ),
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        Icons.bookmark_rounded,
                        size: 12,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
