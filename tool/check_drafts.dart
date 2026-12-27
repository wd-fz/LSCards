import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';

/// Reproducible integration check. Only the choice of legal action is random.
/// Every move crosses the loopback, then the saved log is decoded and verified.
Future<void> main(List<String> args) async {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final count = int.parse(args.firstOrNull ?? '1000');
  if (count < 1) throw ArgumentError.value(count, 'count', 'Must be positive');
  var rng = XorShift32(0xC0A5081E);
  int pick(int choices) {
    final result = rng.take(choices);
    rng = result.$2;
    return result.$1;
  }

  final groups = pack.rules.mainFactions.map((f) => f.id).toList();
  Deck draft(int serial) {
    var round = Draft(
      pack.rules,
      Deck('test $serial', groups[pick(groups.length)], []),
      rng.state,
    );
    while (!round.complete) {
      round = round.choose(pick(round.offers.length));
    }
    return Deck.fromCode(round.deck.code, pack.rules);
  }

  final events = <EventType, int>{};
  final cards = <String>{};
  int mountainEntries = 0, mountainGains = 0, extraDefense = 0, prevented = 0;
  int steps = 0, wins = 0, forecasts = 0, maxTurn = 0, maxActions = 0;
  for (int i = 0; i < count; i++) {
    final lineup = Lineup(
      a: draft(i * 2),
      b: draft(i * 2 + 1),
      seed: rng.state,
      first: i.isEven ? Side.a : Side.b,
    );
    final players = [
      for (int side = 0; side < 2; side++)
        Opponent(pack.rules, level: Difficulty.values[pick(3)]),
    ];
    final match = MatchController.start(pack, lineup);
    try {
      Never problem(String key) =>
          throw StateError('case $i step ${match.revision}: $key');
      while (match.phase != Phase.finished) {
        if (match.revision >= 500) problem('no victory by 500');
        final who = match.active;
        final v = match.view(who);
        // 只在校验器中合并两边各自的明牌，陪练永远只收到行动方视角。
        final other = match.view(who.other);
        final choices = v.legal.where((a) => a is! Resign).toList();
        // Mix generated legal moves and all three AI levels.
        final roll = pick(10);
        final move = (i % 9 == 0 || roll < 3)
            ? choices[pick(choices.length)]
            : players[who.index].choose(v);
        if (move is Play) cards.add(v.hand[move.index]);
        if (move is Resign) problem('unexpected resign');
        final action = GameAction.fromJson(move.toJson());
        final transition = await match.dispatch(who, action);
        if (!transition.accepted) problem('invalid ${action.toJson()}');
        final after = match.view(who);
        final otherAfter = match.view(who.other);
        final units = {
          for (final u in [...after.pieces, ...otherAfter.pieces])
            if (!u.masked) u.uid: u,
        };
        if (units.length != after.pieces.length) problem('missing owner view');
        if (action is Attack) {
          final preview = estimateFire(pack.rules, v, action);
          // The estimate uses the public board only. Check a direct exchange
          // against final damage only when no hidden counter actually fired.
          final interrupted = transition.events.any(
            (event) => event.type == EventType.reveal,
          );
          if (!preview.conditional && !interrupted) {
            int loss(int uid) =>
                v.piece(uid)!.health - (after.piece(uid)?.health ?? 0);
            if (preview.dealt != loss(action.target) ||
                preview.taken != loss(action.unit)) {
              problem('forecast mismatch');
            }
            forecasts++;
          }
        }
        // 独立按事件顺序重建两方山地数量。不能用最终阵型倒推多次召唤。
        final mountains = {
          for (final u in [...v.pieces, ...other.pieces])
            if (!u.masked && u.has(Trait.mountain)) u.uid: u.owner,
        };
        final gains = <int, int>{};
        for (final event in transition.events) {
          final id = event.cardId ?? units[event.source]?.cardId;
          if (event.type == EventType.deploy &&
              id != null &&
              pack.rules[id].traits.contains(Trait.mountain)) {
            mountainEntries++;
            final n = mountains.values
                .where((side) => side == event.side)
                .length;
            if (n > 0) gains[event.source!] = n;
            mountains[event.source!] = event.side!;
          } else if (event.type == EventType.buff && event.code == 'mountain') {
            final n = gains.remove(event.target);
            if (n == null || event.value != n || event.defense != n) {
              problem('mountain bonus');
            }
            mountainGains++;
          } else if (event.type == EventType.convert && event.code == 'unit') {
            // Conversion keeps the same uid but replaces printed traits.
            // It does not count as a deployment or award a mountain bonus.
            final uid = event.source!;
            if (id != null && pack.rules[id].traits.contains(Trait.mountain)) {
              mountains[uid] = event.side!;
            } else {
              mountains.remove(uid);
            }
          } else if (event.type == EventType.trait &&
              event.code == 'mountain') {
            if (event.value! > 0) {
              mountains[event.target!] = event.side!;
            } else {
              mountains.remove(event.target);
            }
          } else if (event.type == EventType.control &&
              mountains.containsKey(event.source)) {
            mountains[event.source!] = event.side!;
          } else if (event.type == EventType.death) {
            mountains.remove(event.source);
          } else if (event.type == EventType.recall ||
              event.type == EventType.suppress) {
            mountains.remove(event.target);
          } else if (event.type == EventType.heal) {
            final u = units[event.target];
            if (u != null &&
                pack.rules[u.cardId].kind.isUnit &&
                u.health > pack.rules[u.cardId].health) {
              extraDefense++;
            }
          } else if (event.type == EventType.damage && event.code == 'immune') {
            if (event.value != 0) problem('immunity damage');
            prevented++;
          }
          events.update(event.type, (x) => x + 1, ifAbsent: () => 1);
        }
        if (gains.isNotEmpty) problem('missing mountain bonus');
        final occupied = <(Side?, Lane, int)>{};
        for (final u in units.values) {
          final away = (u.owner == who ? otherAfter : after).piece(u.uid)!;
          if (away.masked != u.has(Trait.covert)) problem('visibility');
          if (u.slot < 0 || u.slot >= laneSize) problem('slot index');
          if (!occupied.add((
            u.lane == Lane.front ? null : u.owner,
            u.lane,
            u.slot,
          ))) {
            problem('duplicate slot');
          }
          if (u.lane == Lane.front && after.front != u.owner) {
            problem('front contested');
          }
          if (u.has(Trait.smoke) &&
              (u.lane == Lane.front ||
                  u.has(Trait.guard) ||
                  pack.rules[u.cardId].kind == CardKind.fighter)) {
            problem('invalid smoke');
          }
          if (mountains.containsKey(u.uid) != u.has(Trait.mountain)) {
            problem(
              'mountain trait ${u.cardId}, ${transition.events.map((e) => e.type.name)}',
            );
          }
          for (final link in u.links.entries) {
            final partner = units[link.key];
            if (partner == null ||
                partner.uid == u.uid ||
                partner.owner != u.owner ||
                link.value <= 0 ||
                partner.links[u.uid] != link.value) {
              problem('broken link');
            }
          }
          if (u.health > u.maxHealth ||
              (u.health < 1 && after.winner == null)) {
            problem('hp');
          }
        }
        for (final (owner, lane, rank) in occupied) {
          if (rank > 0 && !occupied.contains((owner, lane, rank - 1))) {
            problem('gap in formation');
          }
        }
        // Armed cards still occupy their original slots and already count
        // towards the public hand size. Only their owner sees which are armed.
        for (final (view, rival) in [
          (after, otherAfter),
          (otherAfter, after),
        ]) {
          final p = view.me;
          if (p.handCount != view.hand.length + view.secrets.length ||
              p.secretCount != view.secrets.length ||
              rival.opponent.handCount != p.handCount ||
              rival.opponent.secretCount != 0 ||
              p.handCount > handLimit ||
              p.secretCount > secretLimit ||
              p.credits < 0 ||
              p.credits > creditLimit ||
              p.capacity > creditLimit) {
            problem('resource overflow');
          }
        }
      }
      final state = match.view(Side.a);
      if (state.winner == lineup.first) wins++;
      if (match.revision > maxActions) maxActions = match.revision;
      if (state.turn > maxTurn) maxTurn = state.turn;
      steps += match.revision;
      final replay = ReplayTimeline.verify(
        pack,
        MatchLog.decode(match.log.code),
      );
      if (replay.winner != state.winner ||
          replay.report.points.length != match.revision + 1) {
        problem('replay');
      }
    } finally {
      await match.close();
    }
    if ((i + 1) % 100 == 0) {
      stdout.writeln(
        'Verified ${i + 1} drafted matches / $steps actions / $forecasts direct exchanges',
      );
    }
  }
  stdout.writeln(
    '$mountainEntries mountain entries, $mountainGains boosts, '
    '$extraDefense defense gains above base, $prevented hits prevented',
  );
  stdout.writeln(
    'PASS $count matches, $steps actions, $forecasts unconditional forecasts; first $wins, longest $maxTurn turns, most actions $maxActions, ${cards.length} distinct cards played',
  );
  for (final event in events.entries) {
    stdout.writeln('${event.key.name} ${event.value}');
  }
}
