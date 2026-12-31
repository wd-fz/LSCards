import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../cards/faction_mark.dart';
import '../cards/field_badge.dart';
import '../cards/card_back.dart';
import '../cards/inspect.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';
import 'damage_stamp.dart';
import 'intel.dart';

part 'battle_history.dart';

String signedStat(int n) => n > 0
    ? '+$n'
    : n < 0
    ? '−${-n}'
    : '0';

String statChange(GameEvent event, {required bool headquarters}) {
  final defense = signedStat(event.defense ?? 0);
  return headquarters ? defense : '${signedStat(event.value ?? 0)}/$defense';
}

List<String> describeEvents(
  BuildContext context,
  KPack pack,
  PlayerView before,
  PlayerView? after,
  List<GameEvent> events, {
  String Function(Side)? whoIs,
  void Function(GameEvent, String, List<String>)? onLine,
}) {
  // Never project the final board backwards through a reveal. Each public
  // deployment or unmask changes what subsequent entries may refer to.
  final ids = <int, String?>{
    for (final p in before.pieces)
      p.uid: p.masked || p.has(Trait.covert) ? null : p.cardId,
  };
  String name(int? uid) => ids[uid] != null
      ? pack.name(ids[uid]!)
      : context.tr(ids.containsKey(uid) ? 'event.concealed' : 'event.hidden');
  final lines = <String>[];
  for (final event in events) {
    if (event.privateCounter) continue;
    final who = event.side != null && whoIs != null
        ? whoIs(event.side!)
        : context.tr('player.${event.side?.name}');
    final source = name(event.source);
    final target = name(event.target);
    String change() {
      final id = ids[event.target];
      final hq = id != null && pack.rules[id].kind == CardKind.headquarters;
      final delta = statChange(event, headquarters: hq);
      return hq ? '${context.tr('battle.defense')} $delta' : delta;
    }

    final card = event.cardId == null ? '' : pack.name(event.cardId!);
    final key = 'event.${event.type.name}';
    final text = switch (event.type) {
      EventType.convert when event.code == 'unit' => context.tr(
        key,
        source,
        event.cardId == null ? context.tr('event.concealed') : card,
      ),
      EventType.convert => context.tr('$key.${event.code}', who, event.value),
      EventType.control => context.tr(key, who, source),
      EventType.promote => context.tr(key, target, event.value, event.defense),
      EventType.salvage => context.tr(key, who, target),
      EventType.morale || EventType.intel => context.tr(key, who, event.value),
      EventType.unmask => context.tr(key, card),
      EventType.deploy when event.cardId == null => context.tr(
        'event.covert',
        who,
      ),
      EventType.mulligan ||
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
        event.code!.startsWith('kw:') || event.code == Trait.resistance.name
            ? pack.rules.keywords[event.code!.replaceFirst('kw:', '')]?.label(
                    event.value!.abs(),
                  ) ??
                  event.code!
            : event.code == Trait.armor.name
            ? context.tr('desc.${event.code}', event.value!.abs())
            : context.tr('trait.${event.code}'),
      ),
      EventType.buff when event.code != null => context.tr(
        'event.keywordBoost',
        target,
        pack.rules.keywords[event.code]?.name ??
            context.tr('trait.${event.code}'),
        change(),
      ),
      EventType.buff => context.tr('event.stats', target, change()),
      EventType.fatigue => context.tr(key, who, event.value),
      EventType.cancel => context.tr(key),
      EventType.capacity => context.tr(key, who, signedStat(event.value!)),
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
    if (text.isNotEmpty) {
      lines.add(text);
      if (onLine != null) {
        final cards = switch (event.type) {
          EventType.convert => [ids[event.source], event.cardId],
          EventType.order => [event.cardId, ids[event.target]],
          EventType.reveal ||
          EventType.unmask ||
          EventType.deploy ||
          EventType.overdraw ||
          EventType.death => [event.cardId],
          EventType.attack ||
          EventType.retaliate ||
          EventType.link => [ids[event.source], ids[event.target]],
          EventType.advance ||
          EventType.retreat ||
          EventType.control ||
          EventType.capture => [ids[event.source]],
          EventType.promote ||
          EventType.salvage ||
          EventType.damage ||
          EventType.heal ||
          EventType.buff ||
          EventType.trait ||
          EventType.suppress ||
          EventType.recall ||
          EventType.immunity ||
          EventType.pin => [ids[event.target]],
          _ => const <String?>[],
        };
        onLine(
          event,
          text,
          cards
              .whereType<String>()
              .where((id) => pack.rules.resolve(id) != null)
              .toList(),
        );
      }
    }
    if (event.type == EventType.trait &&
        event.code == Trait.covert.name &&
        event.target != null &&
        (event.value ?? 0) > 0) {
      ids[event.target!] = null;
    }
    if ((event.type == EventType.deploy ||
            event.type == EventType.unmask ||
            event.type == EventType.convert) &&
        event.source != null) {
      ids[event.source!] = event.cardId;
    }
    // Unit IDs cannot be reused during a resolution. Keep the last public
    // identity for salvage and death abilities, without inspecting the hand.
    if (event.type == EventType.recall) ids.remove(event.target);
  }
  return lines;
}

class JournalEntry {
  const JournalEntry(this.event, this.line, this.cards, this.pack);
  final GameEvent event;
  EventType get type => event.type;
  final String line;
  final List<String> cards;
  final KPack pack;

  bool get routine => type == EventType.draw || type == EventType.mulligan;
  bool get hidden => type == EventType.deploy && cards.isEmpty;
}

class RecordRow extends StatelessWidget {
  const RecordRow({super.key, required this.record, this.compact = false});
  final JournalEntry record;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final h = compact ? 49.0 : 76.0;
    final w = h * BattleCardWidget.ratio;
    final tint = switch (record.type) {
      EventType.reveal || EventType.cancel => Tone.gold,
      EventType.attack || EventType.retaliate || EventType.death => Tone.red,
      EventType.order => Tone.cyan,
      EventType.deploy || EventType.heal || EventType.buff => Tone.mint,
      _ => Tone.secondary,
    };
    final ids = record.cards;
    Widget thumb(String id) => Semantics(
      button: true,
      label: record.pack.name(id),
      child: GestureDetector(
        key: ValueKey('log-card-$id'),
        behavior: HitTestBehavior.opaque,
        onTap: () => inspectCard(context, record.pack, id),
        child: ExcludeSemantics(
          child: SizedBox(
            width: w,
            height: h,
            child: BattleCardWidget(
              pack: record.pack,
              card: record.pack.rules[id],
              tilt: false,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 2,
            height: ids.isEmpty && !record.hidden ? 14 : h * .82,
            color: tint,
          ),
          const SizedBox(width: 7),
          if (record.hidden) ...[
            SizedBox(
              width: w,
              height: h,
              child: const CardBack(key: ValueKey('log-card-back')),
            ),
            const SizedBox(width: 8),
          ],
          if (ids.isNotEmpty) ...[
            thumb(ids.first),
            if (ids.length > 1 && !compact) ...[
              Icon(Icons.arrow_right_rounded, color: tint, size: 17),
              thumb(ids.last),
            ],
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              record.line,
              style: TextStyle(
                color: ids.isEmpty ? Tone.secondary : Tone.paper,
                fontSize: compact ? 12 : 14,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LogList extends StatelessWidget {
  const LogList({super.key, required this.logs});
  final List<JournalEntry> logs;
  @override
  Widget build(BuildContext context) => logs.isEmpty
      ? Center(
          child: Text(
            context.tr('battle.empty'),
            style: const TextStyle(color: Tone.dim),
          ),
        )
      : ListView.builder(
          itemCount: logs.length,
          itemBuilder: (_, i) =>
              RecordRow(record: logs[logs.length - 1 - i], compact: true),
        );
}

Future<void> showJournal(
  BuildContext context,
  BattleJournal journal, {
  bool hideVictory = false,
}) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: Text(ctx.tr('battle.transcript')),
    insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
    content: SizedBox(
      width: 460,
      height: 490,
      child: journal.panel(ctx, hideVictory: hideVictory),
    ),
    actions: [
      TextButton.icon(
        key: const ValueKey('journal-history'),
        onPressed: () => showBattleHistory(ctx, journal),
        icon: const Icon(Icons.history),
        label: Text(ctx.tr('ui.battleHistory')),
      ),
      TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: Text(ctx.tr('close')),
      ),
    ],
  ),
);

class FieldStats extends StatelessWidget {
  const FieldStats({
    super.key,
    required this.view,
    required this.pack,
    this.mine = false,
    this.caption,
    this.short = false,
    this.showPiles = true,
    this.stacked = false,
    this.handCount,
  });
  final PlayerView view;
  final KPack pack;
  final bool mine, short, showPiles, stacked;
  final String? caption;
  final int? handCount;

  @override
  Widget build(BuildContext context) {
    final p = mine ? view.me : view.opponent;
    final count = handCount ?? p.handCount;
    final color = mine ? Tone.mint : Tone.red;
    final hq = view.pieces
        .where(
          (u) =>
              u.owner == (mine ? view.side : view.side.other) &&
              !u.masked &&
              pack.rules[u.cardId].kind == CardKind.headquarters,
        )
        .firstOrNull;
    void open(List<String> ids, String title) {
      showDialog<void>(
        context: context,
        builder: (_) =>
            PileStrip(pack: pack, ids: ids, title: context.tr(title)),
      );
    }

    final side =
        caption ??
        context.tr('player.${(mine ? view.side : view.side.other).name}');
    final identity = <Widget>[
      if (!short) ...[
        FactionMark(size: 26, pack: pack, faction: p.faction),
        const SizedBox(width: 7),
        Text(
          '$side · ${pack.name(p.faction)}',
          style: heading(15, color: Tone.paper, spacing: .2),
        ),
        const SizedBox(width: 15),
      ],
      if (hq != null)
        _Stat(
          key: ValueKey(mine ? 'hq-home' : 'hq-away'),
          compact: short,
          icon: Icons.shield_outlined,
          label: context.tr(
            short ? (mine ? 'ui.homeHq' : 'ui.awayHq') : 'kind.headquarters',
          ),
          value: '${hq.health}',
          color: color,
          valueColor: statInk(hq.health, pack.rules[hq.cardId].health),
        ),
      if (p.marks.isNotEmpty) ...[
        const SizedBox(width: 8),
        Tooltip(
          message: p.marks.entries.map((e) => '${e.key} ${e.value}').join('\n'),
          child: _Stat(
            key: ValueKey(mine ? 'marks-home' : 'marks-away'),
            compact: short,
            icon: Icons.radio_button_checked,
            label: p.marks.keys.first.characters.take(short ? 3 : 6).toString(),
            value: '${p.marks.values.first}${p.marks.length > 1 ? '…' : ''}',
            color: Tone.gold,
          ),
        ),
      ],
    ];
    final points = _Stat(
      key: ValueKey(mine ? 'credits-home' : 'credits-away'),
      compact: short,
      icon: Icons.hexagon_rounded,
      label: !mine && short ? '' : context.tr('battle.credits'),
      value: '${p.credits}/${p.capacity}',
      color: p.credits > p.capacity
          ? Tone.mint
          : mine
          ? Stock.amber
          : Tone.secondary,
    );
    final piles = <Widget>[
      if (!mine || !short || p.revealed.isNotEmpty)
        _Count(
          key: ValueKey(mine ? 'intel-home' : 'intel-away'),
          icon: p.revealed.isEmpty
              ? Icons.style_outlined
              : Icons.visibility_outlined,
          label: context.tr('battle.handCount', count, p.revealed.length),
          text: p.revealed.isEmpty ? '$count' : '${p.revealed.length}/$count',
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
      if (!short)
        _Count(
          icon: Icons.layers_outlined,
          label: context.tr('battle.deck'),
          text: '${p.deckCount}',
        ),
      if (!short)
        _Count(
          icon: Icons.delete_outline,
          label: context.tr('battle.discard'),
          text: '${p.discard.length}',
          onTap: showPiles ? () => open(p.discard, 'battle.discard') : null,
        ),
    ];
    final credits = mine && p.capacity > 0 && p.capacity <= creditLimit
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              points,
              _CreditGauge(
                available: p.credits,
                capacity: p.capacity,
                large: stacked,
              ),
            ],
          )
        : points;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: identity),
                const SizedBox(height: 5),
                credits,
                const SizedBox(height: 5),
                Row(mainAxisSize: MainAxisSize.min, children: piles),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...identity,
                SizedBox(width: short ? 7 : 14),
                credits,
                SizedBox(width: short ? 5 : 16),
                ...piles,
              ],
            ),
    );
  }
}

class _CreditGauge extends StatelessWidget {
  const _CreditGauge({
    required this.available,
    required this.capacity,
    required this.large,
  });
  final int available, capacity;
  final bool large;

  int get count => available > capacity ? available : capacity;
  bool get dense => count > naturalCreditLimit;

  @override
  Widget build(BuildContext context) => Container(
    margin: EdgeInsets.only(top: large ? 3 : 1),
    padding: EdgeInsets.symmetric(
      horizontal: large ? 8 : 2,
      vertical: large ? 5 : 0,
    ),
    decoration: large ? Stock.plaque(color: Stock.black) : null,
    child: Transform(
      transform: Matrix4.skewX(-.18),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: (large ? 12.0 : 5.0) / (dense ? 2 : 1),
              height: large ? 17 : 5,
              margin: EdgeInsets.symmetric(
                horizontal: (large ? 2.0 : 1.0) / (dense ? 2 : 1),
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(large ? 2 : 1),
                color: i >= capacity
                    ? Tone.mint
                    : i < available
                    ? Stock.amber
                    : const Color(0xff61594c),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    super.key,
    required this.compact,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.valueColor,
  });
  final bool compact;
  final IconData icon;
  final String label, value;
  final Color color;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${label.isEmpty ? context.tr('battle.credits') : label} $value',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact || label.isEmpty) ...[
          Icon(icon, size: compact ? 14 : 18, color: color),
          const SizedBox(width: 4),
        ],
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: heading(compact ? 13 : 14, color: color, spacing: 0),
          ),
          const SizedBox(width: 5),
        ],
        Text(
          value,
          style: figures(
            compact ? 21 : 24,
            color: valueColor ?? color,
            spacing: 0,
          ),
        ),
      ],
    ),
  );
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
            opening
                ? (view.canAct ? 'phase.mulligan' : 'ui.confirmed')
                : view.canAct
                ? 'room.myTurn'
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

/// Record only projected events. A payment belongs to the next public action,
/// never to a concealed counter or to the other player's turn.
class BattleJournal extends ChangeNotifier {
  final _turns = <int, List<JournalEntry>>{};
  final records = <JournalEntry>[];
  final history = <BattleTrace>[];
  void clear() {
    _turns.clear();
    records.clear();
    history.clear();
    notifyListeners();
  }

  void append(
    BuildContext c,
    KPack pack,
    PlayerView before,
    PlayerView? after,
    List<GameEvent> events,
    String Function(Side) who,
  ) {
    var turn = after == null && _turns.isEmpty
        ? (before.turn - events.where((e) => e.type == EventType.turn).length)
              .clamp(0, before.turn)
        : before.turn;
    int? cost;
    final owners = {for (final p in before.pieces) p.uid: p.owner};
    BattleTrace? current;
    final deaths = <int, JournalEntry>{};
    final deathEffects = <int, BattleTrace>{};
    BattleTrace startTrace(JournalEntry line) {
      final event = line.event;
      final owner = event.side ?? owners[event.source] ?? before.active;
      final trace = BattleTrace(turn, owner == before.side, who(owner), line);
      history.add(trace);
      return trace;
    }

    // A revealed counter has its own row. Resume the original order only
    // after the public reaction window, never infer a private counter.
    BattleTrace? order;
    int? resume;
    var position = -1;
    final previousCount = history.length;
    describeEvents(
      c,
      pack,
      before,
      after,
      events,
      whoIs: who,
      onLine: (e, text, cards) {
        position = events.indexOf(e, position + 1);
        if (resume != null && position >= resume!) {
          current = order;
          resume = null;
        }
        if (e.type == EventType.turn) {
          turn++;
          cost = null;
          current = null;
          order = null;
          resume = null;
          deaths.clear();
          deathEffects.clear();
        }
        if (e.type == EventType.credits &&
            (e.value ?? 0) < 0 &&
            e.code != 'effect') {
          cost = e.value!.abs();
          return;
        }
        if (cost != null &&
            const {
              EventType.attack,
              EventType.advance,
              EventType.deploy,
              EventType.order,
            }.contains(e.type)) {
          text = '$text（${c.tr('ui.costLine', cost)}）';
          cost = null;
        }
        final item = JournalEntry(e, text, cards, pack);
        records.add(item);
        (_turns[turn] ??= []).add(item);
        if (e.source != null &&
            e.side != null &&
            (e.type == EventType.deploy || e.type == EventType.control)) {
          owners[e.source!] = e.side!;
        }
        if (e.type == EventType.victory && current != null) {
          // HQ destruction emits victory directly, without a death event.
          final finalView = after ?? before;
          for (final p in finalView.pieces) {
            if (!p.masked &&
                p.health <= 0 &&
                pack.rules[p.cardId].kind == CardKind.headquarters &&
                current!.loss(p.uid) != null) {
              current!.fallenHq = p.uid;
            }
          }
        }
        if (item.routine ||
            e.type == EventType.turn ||
            e.type == EventType.victory ||
            e.type == EventType.credits) {
          return;
        }
        // Keep casualties with the action that caused them. Only open a
        // separate death trace if the fallen unit actually fires an effect.
        if (e.type == EventType.death && e.source != null) {
          deaths[e.source!] = item;
        } else if (e.type == EventType.damage && deaths[e.source] != null) {
          current = deathEffects.putIfAbsent(
            e.source!,
            () => startTrace(deaths[e.source]!),
          );
        } else if (e.type == EventType.damage &&
            e.source == null &&
            order != null &&
            resume == null) {
          current = order;
        }
        if (current == null || BattleTrace.starts(item, current!)) {
          current = startTrace(item);
          if (e.type == EventType.order) {
            order = current;
            resume = e.responseEvents > 0
                ? position + 1 + e.responseEvents
                : null;
          } else if (resume == null) {
            order = null;
          }
        } else {
          current!.effects.add(item);
        }
      },
    );
    if (history.length != previousCount && hasListeners) notifyListeners();
  }

  String summary(int turn) {
    final records = _turns[turn - 1];
    if (turn < 2 || records == null) return '';
    return records
        .skip(1)
        .where((r) => !r.routine)
        .map((r) => r.line)
        .take(3)
        .join(' · ');
  }

  Widget panel(BuildContext c, {bool hideVictory = false}) {
    if (_turns.isEmpty) return LogList(logs: const []);
    return ListView(
      children: [
        for (final turn in _turns.keys.toList().reversed) ...[
          Text(
            turn == 0 ? c.tr('phase.mulligan') : c.tr('turn', turn),
            style: heading(16, color: Tone.gold),
          ),
          for (final r in _turns[turn]!)
            if (!r.routine && (!hideVictory || r.type != EventType.victory))
              RecordRow(record: r),
          if (_turns[turn]!.any((r) => r.routine))
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(c.tr('ui.routine')),
              children: [
                for (final r in _turns[turn]!.where((r) => r.routine))
                  Text(r.line),
              ],
            ),
          const Divider(),
        ],
      ],
    );
  }
}
