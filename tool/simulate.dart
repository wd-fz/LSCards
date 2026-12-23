import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';

Future<MatchLog> duel(KPack pack, int index) async {
  final factions = pack.rules.mainFactions.map((f) => f.id).toList();
  Deck starter(int seat) {
    final id = factions[(index + seat) % factions.length];
    return Deck.starter(pack.rules, id, pack.name(id));
  }

  final match = MatchController.start(
    pack,
    Lineup(a: starter(0), b: starter(1), seed: 12345 + index * 977),
  );
  final bots = [Opponent(pack.rules), Opponent(pack.rules)];
  try {
    while (match.phase != Phase.finished && match.revision < 500) {
      final seat = match.active;
      final action = bots[seat.index].choose(match.view(seat));
      final result = await match.dispatch(seat, action);
      if (!result.accepted) {
        throw StateError('Game $index: ${result.error} ${action.toJson()}');
      }
    }
    if (match.winner == null) throw StateError('Unfinished game $index');
    return match.log;
  } finally {
    await match.close();
  }
}

Future<void> main(List<String> args) async {
  final folder = Directory(args.firstOrNull ?? 'build/duels')
    ..createSync(recursive: true);
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final count = args.length < 2 ? 20 : int.parse(args[1]);
  final wins = <String, int>{};
  var total = 0;
  var first = 0;
  for (var i = 0; i < count; i++) {
    final log = await duel(pack, i);
    final file = File(
      '${folder.path}/match-${(i + 1).toString().padLeft(3, '0')}.json',
    );
    file.writeAsStringSync(canonicalJson(log.toJson()));
    final checked = ReplayTimeline.verify(
      pack,
      MatchLog.fromJson(asJson(readJson(file.readAsBytesSync()))),
    );
    final side = checked.winner!;
    final id = checked.view(checked.length - 1, side).me.faction;
    wins[id] = (wins[id] ?? 0) + 1;
    if (side == Side.a) first++;
    total += log.actions.length;
    stdout.writeln(
      '${i + 1} ${side.name} $id ${checked.turns} turns ${log.actions.length} actions ${log.finalHash.substring(0, 12)}',
    );
  }
  stdout.writeln(
    'Verified $count replays, $total actions, first $first, wins $wins',
  );
}
