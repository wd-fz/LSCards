import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/core.dart';
import '../state/desk.dart';
import '../state/friend_vault.dart';
import '../state/match_controller.dart';
import '../state/store.dart';
import '../state/vault.dart';
import 'battle/replay.dart';
import 'cards/card_trail.dart';
import 'friends/hub.dart';
import 'share.dart';
import 'style.dart';
import 'words.dart';

class BattleHistory extends ConsumerWidget {
  const BattleHistory({super.key, this.online = false});
  final bool online;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desk = ref.watch(deskProvider);
    final stats = desk.stats;
    void open(String code) {
      late ReplayTimeline timeline;
      try {
        timeline = ref.read(deskProvider.notifier).openReplay(code);
      } catch (_) {
        notice(context, context.tr('history.invalid'));
        return;
      }
      push<void>(context, ReplayScreen(pack: desk.pack, timeline: timeline));
    }

    Future<void> load() async {
      final code = await receiveText(
        context,
        context.tr('history.import'),
        context.tr('history.input'),
      );
      if (context.mounted && code != null) open(code);
    }

    return FieldPage(
      title: context.tr('record'),
      subtitle: 'AFTER ACTION',
      actions: [
        TextButton.icon(
          key: const ValueKey('open-replay-code'),
          onPressed: load,
          icon: const Icon(Icons.file_download_outlined, size: 20),
          label: Text(context.tr('history.import')),
        ),
      ],
      body: DefaultTabController(
        length: 2,
        initialIndex: online ? 1 : 0,
        child: Column(
          children: [
            TabBar(
              tabs: [
                Tab(text: context.tr('ui.history')),
                Tab(text: context.tr('ui.online')),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 850),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 22, 16, 30),
                        children: [
                          Row(
                            children: [
                              _count(context, 'wins', stats.wins, Tone.mint),
                              _count(context, 'losses', stats.losses, Tone.red),
                              _count(
                                context,
                                'hotGames',
                                stats.hotseat,
                                Tone.gold,
                              ),
                            ],
                          ),
                          const SizedBox(height: 19),
                          Text(
                            context.tr('history.recent'),
                            style: heading(18),
                          ),
                          const SizedBox(height: 14),
                          if (stats.recent.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 36),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.history_toggle_off_outlined,
                                    size: 48,
                                    color: Tone.stroke,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    context.tr('history.empty'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Tone.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          for (final (i, r) in stats.recent.indexed)
                            _record(context, desk, r, i, () => open(r.code)),
                        ],
                      ),
                    ),
                  ),
                  FriendRecords(
                    desk: desk,
                    vault: FriendVault(
                      ModStore.scope(
                        ref.read(resourcesProvider).store,
                        desk.slot,
                      ),
                      desk.pack,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _count(BuildContext context, String label, int count, Color color) =>
      Expanded(
        child: Column(
          children: [
            Text('$count', style: figures(36, color: color)),
            const SizedBox(height: 5),
            Text(
              context.tr(label),
              style: const TextStyle(color: Tone.secondary, fontSize: 13),
            ),
          ],
        ),
      );

  Widget _record(
    BuildContext context,
    Desk desk,
    BattleRecord r,
    int i,
    VoidCallback replay,
  ) {
    final small = MediaQuery.sizeOf(context).width < 580;
    final ai = r.mode == MatchMode.practice;
    final win = r.winner == Side.a;
    final label = ai
        ? context.tr(win ? 'battle.victory' : 'battle.defeat')
        : context.tr('history.winner', context.tr('player.${r.winner.name}'));
    final color = ai ? (win ? Tone.mint : Tone.red) : Tone.gold;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Tone.panel,
        borderRadius: corners,
        child: InkWell(
          key: ValueKey('open-replay-$i'),
          onTap: replay,
          child: Padding(
            padding: EdgeInsets.only(
              left: small ? 9 : 18,
              top: 12,
              bottom: 12,
              right: 5,
            ),
            child: Row(
              children: [
                if (!small) ...[
                  const Icon(
                    Icons.play_circle_outline_rounded,
                    size: 30,
                    color: Tone.gold,
                  ),
                  const SizedBox(width: 15),
                ],
                SizedBox(
                  width: small ? 51 : 69,
                  child: Text(
                    label,
                    style: heading(small ? 13 : 16, color: color, spacing: .1),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${desk.pack.name(r.a)}  /  ${desk.pack.name(r.b)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: heading(small ? 14 : 17, spacing: 0),
                      ),
                      CardTrail(
                        pack: desk.pack,
                        ids: r.cards,
                        factions: [r.a, r.b],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${context.tr(r.mode.name)}    ·    ${context.tr('turn', r.turns)}  ${r.date ?? ''}',
                        style: const TextStyle(
                          color: Tone.secondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('share-replay-$i'),
                  tooltip: context.tr('history.export'),
                  icon: const Icon(Icons.ios_share, size: 19),
                  onPressed: () => shareText(
                    context,
                    context.tr('history.export'),
                    context.tr('history.codeHelp'),
                    r.code,
                  ),
                ),
                if (!small)
                  const Icon(Icons.chevron_right, color: Tone.secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
