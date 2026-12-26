import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';

import 'credit_audit.dart';
import 'field_audit.dart';

/// Round robin with the same shuffle seed for both seat assignments.
/// Measures the bundled bot's play, not win rates against human players.
void main(List<String> args) {
  final rounds = int.parse(args.firstOrNull ?? '36');
  if (rounds < 1) throw ArgumentError.value(rounds, 'rounds');
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final rules = pack.rules;
  final engine = GameEngine(rules);
  final audit = args.contains('--audit') ? CreditAudit(rules) : null;
  final field = args.contains('--audit') ? FieldAudit(engine) : null;
  final bot = Opponent(
    rules,
    level: Difficulty.values.byName(args.elementAtOrNull(1) ?? 'officer'),
  );
  final decks = [
    for (final f in rules.mainFactions)
      Deck.starter(rules, f.id, pack.name(f.id)),
    ...presets(pack, strict: true),
  ];
  if (decks.length < 2) throw StateError('Two decks required');
  for (final deck in decks) {
    deck.validate(rules);
  }
  final wins = List.filled(decks.length, 0);
  var total = 0, openers = 0, steps = 0;
  for (var r = 0; r < rounds; r++) {
    for (var i = 0; i < decks.length; i++) {
      for (var j = i + 1; j < decks.length; j++) {
        final index = (r * decks.length + i) * decks.length + j;
        final seed = (74021 + index * 977) & XorShift32.mask;
        for (final (a, b) in [(i, j), (j, i)]) {
          var state = engine.start(
            decks[a].loadout,
            decks[b].loadout,
            seed: seed,
          );
          while (state.winner == null) {
            if (state.revision >= 500) {
              throw StateError('Stalled $a/$b @ $seed');
            }
            final side = state.active;
            final view = engine.view(state, side);
            final move = bot.choose(view);
            final transition = engine.apply(state, side, move);
            if (!transition.accepted) {
              throw StateError('Rejected $a/$b @ $seed: ${move.toJson()}');
            }
            audit?.check(state, view, move, transition);
            field?.check(state, move, transition);
            state = transition.state;
          }
          final firstWon = state.winner == Side.a;
          if (firstWon) openers++;
          wins[firstWon ? a : b]++;
          total++;
          steps += state.revision;
        }
      }
    }
  }

  String rate(int n, int count) =>
      '$n/$count (${(n * 100 / count).toStringAsFixed(1)}%)';
  stdout.writeln('${bot.level.name} · $total games · $steps actions');
  if (audit != null) stdout.writeln(audit);
  if (field != null) stdout.writeln(field);
  stdout.writeln('First player ${rate(openers, total)}');
  final matches = 2 * rounds * (decks.length - 1);
  for (final (index, deck) in decks.indexed) {
    stdout.writeln('${deck.name} ${rate(wins[index], matches)}');
  }
}
