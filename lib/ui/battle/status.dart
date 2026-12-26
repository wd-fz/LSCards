import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/inspect.dart';
import '../style.dart';
import '../words.dart';
import 'intel.dart';

String signedStat(int n) => n > 0
    ? '+$n'
    : n < 0
    ? '−${-n}'
    : '0';

String statChange(GameEvent event) =>
    '${signedStat(event.value ?? 0)}/${signedStat(event.defense ?? 0)}';

List<String> describeEvents(
  BuildContext context,
  KPack pack,
  PlayerView before,
  PlayerView? after,
  List<GameEvent> events,
) {
  final names = {
    for (final p in [...?after?.pieces, ...before.pieces])
      p.uid: p.has(Trait.covert)
          ? context.tr('event.concealed')
          : pack.name(p.cardId),
  };
  final lines = <String>[];
  for (final event in events) {
    final who = context.tr('player.${event.side?.name}');
    final source = names[event.source] ?? context.tr('event.hidden');
    final target = names[event.target] ?? context.tr('event.hidden');
    final card = event.cardId == null ? '' : pack.name(event.cardId!);
    final key = 'event.${event.type.name}';
    final text = switch (event.type) {
      EventType.control => context.tr(key, who, source),
      EventType.morale || EventType.intel => context.tr(key, who, event.value),
      EventType.unmask => context.tr(key, card),
      EventType.deploy when event.cardId == null => context.tr(
        'event.covert',
        who,
      ),
      EventType.mulligan ||
      EventType.secretSet ||
      EventType.turn ||
      EventType.victory ||
      EventType.draw => context.tr(key, who),
      EventType.capture =>
        event.side == null ? context.tr('event.neutral') : context.tr(key, who),
      EventType.attack => context.tr(key, source, target),
      EventType.retreat ||
      EventType.advance ||
      EventType.death ||
      EventType.retaliate => context.tr(key, source),
      EventType.damage when event.code == 'immune' => context.tr(
        'event.protected',
        target,
      ),
      EventType.immunity => context.tr(
        event.value == 0 ? 'event.vulnerable' : key,
        target,
      ),
      EventType.link when (event.value ?? 0) > 0 => context.tr(
        key,
        source,
        target,
        event.value,
      ),
      EventType.link => context.tr(
        'event.unlink',
        target,
        signedStat(event.value!),
      ),
      EventType.damage ||
      EventType.heal => context.tr(key, target, event.value),
      EventType.order ||
      EventType.deploy ||
      EventType.overdraw ||
      EventType.reveal => context.tr(key, who, card),
      EventType.suppress || EventType.recall => context.tr(key, target),
      EventType.pin => context.tr(
        event.value == 0 ? 'event.unpin' : key,
        target,
      ),
      EventType.trait when event.code != null => context.tr(
        (event.value ?? 0) > 0 ? 'event.gainTrait' : 'event.loseTrait',
        target,
        event.code == Trait.armor.name
            ? context.tr('desc.armor', event.value!.abs())
            : context.tr('trait.${event.code}'),
      ),
      EventType.buff when event.code != null => context.tr(
        'event.keywordBoost',
        target,
        context.tr('trait.${event.code}'),
        statChange(event),
      ),
      EventType.buff => context.tr('event.stats', target, statChange(event)),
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
      EventType.credits when event.value != null => context.tr(
        event.code == 'effect' ? 'event.supply' : 'event.payment',
        who,
        signedStat(event.value!),
      ),
      _ => '',
    };
    if (text.isNotEmpty) lines.add(text);
    if (event.type == EventType.trait &&
        event.code == Trait.covert.name &&
        event.target != null &&
        (event.value ?? 0) > 0) {
      names[event.target!] = context.tr('event.concealed');
    }
    if ((event.type == EventType.deploy || event.type == EventType.unmask) &&
        event.source != null) {
      names[event.source!] = event.cardId == null
          ? context.tr('event.concealed')
          : card;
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
    this.uid,
  });
  final PlayerView view;
  final KPack pack;
  final List<String> logs;
  final String? focus;
  final int? uid;

  @override
  Widget build(BuildContext context) {
    final card = pack.rules.cards[focus];
    final piece = uid == null ? null : view.piece(uid!);
    final mountain = card == null || piece != null
        ? 0
        : mountainBonus(pack.rules, view.pieces, view.side, card);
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
                        inspected: piece,
                        mountain: mountain,
                        tilt: false,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (piece != null && piece.origin != piece.owner)
                      Text(
                        context.tr(
                          'battle.controlled',
                          context.tr('player.${piece.origin.name}'),
                        ),
                        style: const TextStyle(color: Tone.gold),
                      ),
                    if (piece != null) ...[
                      Text(
                        context.tr(
                          'battle.liveStats',
                          piece.attack,
                          piece.health,
                        ),
                        key: const ValueKey('live-stats'),
                        style: heading(17, color: Tone.mint, spacing: .2),
                      ),
                      if (piece.attack != card.attack ||
                          piece.health != card.health)
                        Text(
                          context.tr(
                            'battle.baseStats',
                            card.attack,
                            card.health,
                          ),
                          style: const TextStyle(
                            color: Tone.secondary,
                            fontSize: 13,
                          ),
                        ),
                      if (piece.pinned)
                        Text(
                          context.tr('battle.pinned'),
                          style: heading(14, color: Tone.gold),
                        ),
                      if (piece.suppressed)
                        Text(
                          context.tr('battle.suppressed'),
                          style: heading(14, color: Tone.red),
                        ),
                      if (piece.immune ||
                          piece.links.isNotEmpty ||
                          piece.traits.isNotEmpty ||
                          card.traits.isNotEmpty)
                        Text(
                          activeTraits(context, piece),
                          style: const TextStyle(
                            height: 1.55,
                            fontSize: 13,
                            color: Tone.secondary,
                          ),
                        ),
                    ] else ...[
                      if (mountain > 0)
                        Text(
                          context.tr(
                            'battle.mountainPreview',
                            mountain,
                            card.attack + mountain,
                            card.health + mountain,
                          ),
                          style: heading(14, color: Tone.mint, spacing: 0),
                        ),
                      if (card.traits.contains(Trait.cooperation))
                        Text(
                          context.tr(
                            view.moraleCost(card) == 0
                                ? 'battle.moraleSafe'
                                : view.homeImmune
                                ? 'battle.moraleShield'
                                : 'battle.moraleRisk',
                            view.moraleCost(card),
                          ),
                          style: heading(
                            14,
                            color: view.moraleCost(card) == 0 || view.homeImmune
                                ? Tone.mint
                                : Tone.red,
                            spacing: 0,
                          ),
                        ),
                      if (card.cost > view.me.credits)
                        Text(
                          context.tr(
                            'battle.shortfall',
                            card.cost - view.me.credits,
                          ),
                          style: heading(14, color: Tone.gold),
                        ),
                      if (card.abilities.isNotEmpty)
                        Text(
                          pack.description(card.id),
                          style: const TextStyle(
                            color: Tone.secondary,
                            height: 1.5,
                            fontSize: 13,
                          ),
                        ),
                    ],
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
          if (!mine || !short || p.revealed.isNotEmpty)
            _Count(
              key: ValueKey(mine ? 'intel-home' : 'intel-away'),
              icon: p.revealed.isEmpty
                  ? Icons.style_outlined
                  : Icons.visibility_outlined,
              label: context.tr(
                'battle.handCount',
                p.handCount,
                p.revealed.length,
              ),
              text: p.revealed.isEmpty
                  ? '${p.handCount}'
                  : '${p.revealed.length}/${p.handCount}',
              color: p.revealed.isEmpty
                  ? Tone.secondary
                  : mine
                  ? Tone.red
                  : Tone.mint,
              onTap: showPiles
                  ? () => showDialog<void>(
                      context: context,
                      builder: (_) => IntelSheet(pack: pack, view: view),
                    )
                  : null,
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
    this.online = false,
  });
  final PlayerView view;
  final bool short, bot, online;
  @override
  Widget build(BuildContext context) {
    final opening = view.phase == Phase.mulligan;
    final status = opening
        ? context.tr('phase.mulligan')
        : context.tr('turn', view.turn);
    final player = online
        ? context.tr(
            view.active == view.side
                ? 'room.myTurn'
                : opening
                ? 'room.waitCard'
                : 'room.theirTurn',
          )
        : bot
        ? context.tr('aiTurn')
        : context.tr('acting', context.tr('player.${view.active.name}'));
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        short ? (bot || online ? player : status) : '$status    /    $player',
        style: heading(14, color: bot ? Tone.red : Tone.gold, spacing: .5),
      ),
    );
  }
}
