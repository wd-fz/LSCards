import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/inspect.dart';
import '../style.dart';
import '../words.dart';

List<String> describeEvents(
  BuildContext context,
  KPack pack,
  PlayerView before,
  PlayerView? after,
  List<GameEvent> events,
) {
  final names = {
    for (final p in [...before.pieces, ...?after?.pieces])
      p.uid: pack.name(p.cardId),
  };
  final lines = <String>[];
  for (final event in events) {
    final who = context.tr('player.${event.side?.name}');
    final source = names[event.source] ?? context.tr('event.hidden');
    final target = names[event.target] ?? context.tr('event.hidden');
    final card = event.cardId == null ? '' : pack.name(event.cardId!);
    final key = 'event.${event.type.name}';
    final text = switch (event.type) {
      EventType.mulligan ||
      EventType.secretSet ||
      EventType.turn ||
      EventType.victory ||
      EventType.draw => context.tr(key, who),
      EventType.capture =>
        event.side == null ? context.tr('event.neutral') : context.tr(key, who),
      EventType.attack => context.tr(key, source, target),
      EventType.advance ||
      EventType.death ||
      EventType.retaliate => context.tr(key, source),
      EventType.damage ||
      EventType.heal => context.tr(key, target, event.value),
      EventType.order ||
      EventType.deploy ||
      EventType.overdraw ||
      EventType.reveal => context.tr(key, who, card),
      EventType.suppress ||
      EventType.recall ||
      EventType.trait ||
      EventType.buff => context.tr(key, target),
      EventType.fatigue => context.tr(key, who, event.value),
      EventType.cancel => context.tr(key),
      EventType.credits when event.code == 'disarm' => context.tr(
        'event.disarm',
        who,
      ),
      EventType.credits when event.code == 'reserve' => context.tr(
        'event.reserve',
        who,
      ),
      _ => '',
    };
    if (text.isNotEmpty) lines.add(text);
    if (event.type == EventType.deploy && event.source != null) {
      names[event.source!] = card;
    }
  }
  return lines;
}

class BattleRail extends StatelessWidget {
  const BattleRail({
    super.key,
    required this.view,
    required this.pack,
    required this.logs,
    required this.focus,
  });
  final PlayerView view;
  final KPack pack;
  final List<String> logs;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final card = pack.rules.cards[focus];
    return Container(
      margin: const EdgeInsets.fromLTRB(6, 9, 12, 6),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        border: Border.all(color: Tone.stroke),
        borderRadius: corners,
        color: Tone.deep.withValues(alpha: .65),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (card != null)
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: BattleCardWidget.ratio,
                      child: BattleCardWidget(
                        pack: pack,
                        card: card,
                        tilt: false,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      pack.description(card.id),
                      style: const TextStyle(
                        color: Tone.secondary,
                        height: 1.5,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Row(
              children: [
                const Icon(Icons.list_alt, color: Tone.gold, size: 18),
                const SizedBox(width: 7),
                Text(context.tr('battle.last'), style: heading(15)),
              ],
            ),
            const Divider(height: 22),
            Expanded(child: LogList(logs: logs)),
            const Divider(),
            Text(
              context.tr('battle.inspect'),
              style: const TextStyle(color: Tone.dim, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class LogList extends StatelessWidget {
  const LogList({super.key, required this.logs});
  final List<String> logs;
  @override
  Widget build(BuildContext context) => logs.isEmpty
      ? Center(
          child: Text(
            context.tr('battle.empty'),
            style: const TextStyle(color: Tone.dim),
          ),
        )
      : ListView.separated(
          itemCount: logs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 11),
          itemBuilder: (context, i) => Text(
            logs[logs.length - 1 - i],
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: i == 0 ? Tone.paper : Tone.secondary,
            ),
          ),
        );
}

class FieldStats extends StatelessWidget {
  const FieldStats({
    super.key,
    required this.view,
    required this.pack,
    this.mine = false,
    this.short = false,
    this.showPiles = true,
    this.onDisarm,
  });
  final PlayerView view;
  final KPack pack;
  final bool mine, short, showPiles;
  final ValueChanged<int>? onDisarm;

  @override
  Widget build(BuildContext context) {
    final p = mine ? view.me : view.opponent;
    final color = factionColor(pack, p.faction);
    void open(List<String> ids, String title) {
      showDialog<void>(
        context: context,
        builder: (_) => PileStrip(
          pack: pack,
          ids: ids,
          title: context.tr(title),
          onDisarm: title == 'battle.secrets' && view.canAct ? onDisarm : null,
        ),
      );
    }

    final side = context.tr(
      'player.${(mine ? view.side : view.side.other).name}',
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!short) ...[
            CommandMark(size: 28, color: color),
            const SizedBox(width: 8),
          ],
          Text(
            short ? side : '$side  ·  ${pack.name(p.faction)}',
            style: heading(short ? 14 : 16, color: color, spacing: .2),
          ),
          const SizedBox(width: 14),
          _Count(
            icon: Icons.hexagon_rounded,
            label: context.tr('battle.credits'),
            text: '${p.credits}/${p.capacity}',
            color: Tone.gold,
          ),
          if (!mine || !short)
            _Count(
              icon: Icons.style_outlined,
              label: context.tr('battle.hand'),
              text: '${p.handCount}',
            ),
          _Count(
            icon: Icons.layers_outlined,
            label: context.tr('battle.deck'),
            text: '${p.deckCount}',
          ),
          if (!short || p.secretCount > 0)
            _Count(
              key: mine ? const ValueKey('my-counters') : null,
              icon: Icons.radar,
              label: context.tr('battle.secret'),
              text: '${p.secretCount}',
              color: p.secretCount > 0 ? Tone.gold : Tone.dim,
              onTap: mine && showPiles
                  ? () => open(view.secrets, 'battle.secrets')
                  : null,
            ),
          if (!short || mine)
            _Count(
              icon: Icons.delete_outline,
              label: context.tr('battle.discard'),
              text: '${p.discard.length}',
              onTap: showPiles ? () => open(p.discard, 'battle.discard') : null,
            ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({
    super.key,
    required this.icon,
    required this.label,
    required this.text,
    this.color = Tone.secondary,
    this.onTap,
  });
  final IconData icon;
  final String label, text;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: InkWell(
      onTap: onTap,
      borderRadius: corners,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(3, 7, 9, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(text, style: figures(18, color: color)),
          ],
        ),
      ),
    ),
  );
}

class TurnBanner extends StatelessWidget {
  const TurnBanner({
    super.key,
    required this.view,
    required this.short,
    this.bot = false,
  });
  final PlayerView view;
  final bool short, bot;
  @override
  Widget build(BuildContext context) {
    final opening = view.phase == Phase.mulligan;
    final status = opening
        ? context.tr('phase.mulligan')
        : context.tr('turn', view.turn);
    final player = bot
        ? context.tr('aiTurn')
        : context.tr('acting', context.tr('player.${view.active.name}'));
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        short ? (bot ? player : status) : '$status    /    $player',
        style: heading(14, color: bot ? Tone.red : Tone.gold, spacing: .5),
      ),
    );
  }
}
