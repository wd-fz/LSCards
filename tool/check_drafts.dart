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
        if (action is Attack) {
          final preview = estimateFire(pack.rules, v, action);
          if (!preview.conditional) {
            int loss(int uid) =>
                v.piece(uid)!.health - (after.piece(uid)?.health ?? 0);
            if (preview.dealt != loss(action.target) ||
                preview.taken != loss(action.unit)) {
              problem('forecast mismatch');
            }
            forecasts++;
          }
        }
        for (final event in transition.events) {
          events.update(event.type, (x) => x + 1, ifAbsent: () => 1);
        }
        final occupied = <(Side?, Lane, int)>{};
        for (final u in after.pieces) {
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
          if (u.lane == Lane.front && u.has(Trait.smoke)) {
            problem('smoke on the front');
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
        for (final p in [after.me, after.opponent]) {
          if (p.handCount + p.secretCount > handLimit ||
              p.secretCount > secretLimit ||
              p.credits < 0 ||
              p.credits > creditLimit) {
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
    'PASS $count matches, $steps actions, $forecasts unconditional forecasts; first $wins, longest $maxTurn turns, most actions $maxActions, ${cards.length} distinct cards played',
  );
  for (final event in events.entries) {
    stdout.writeln('${event.key.name} ${event.value}');
  }
}
