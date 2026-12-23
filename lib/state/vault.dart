import 'dart:convert';

import '../core/core.dart';
import '../pack/kpack.dart';
import 'match_controller.dart';
import 'store.dart';

final class BattleRecord {
  BattleRecord._(
    this.id,
    this.mode,
    this.a,
    this.b,
    this.winner,
    this.turns,
    this._code,
  );

  final String id, a, b, _code;
  final Side winner;
  final MatchMode mode;
  final int turns;
  ReplayTimeline replay(KPack pack) =>
      ReplayTimeline.verify(pack, MatchLog.decode(_code));
  String get code => _code;

  factory BattleRecord._fromJson(Json j) => BattleRecord._(
    j['id'] as String,
    MatchMode.values.byName(j['mode'] as String),
    j['a'] as String,
    j['b'] as String,
    Side.values.byName(j['winner'] as String),
    j['turns'] as int,
    j['code'] as String,
  );

  Json _toJson() => {
    'id': id,
    'mode': mode.name,
    'a': a,
    'b': b,
    'winner': winner.name,
    'turns': turns,
    'code': _code,
  };
}

typedef Statistics = ({
  int wins,
  int losses,
  int hotseat,
  List<BattleRecord> recent,
});

/// A saved game never becomes publicly browsable history until it is over.
final class BattleVault {
  BattleVault(this.store, KPack pack) : _key = 'matches.v2.${pack.rulesHash}';
  final LocalStore store;
  final String _key;

  Future<bool> hasPending() async => (await store.get('$_key.active')) != null;
  Future<MatchLog?> pending() async {
    final code = await store.get('$_key.active');
    return code == null ? null : MatchLog.decode(code);
  }

  Future<void> discardPending() => store.remove('$_key.active');

  Future<Statistics> stats() async {
    final data = await store.get(_key);
    if (data == null) {
      return (wins: 0, losses: 0, hotseat: 0, recent: <BattleRecord>[]);
    }
    final json = asJson(jsonDecode(data));
    return (
      wins: json['wins'] as int,
      losses: json['losses'] as int,
      hotseat: json['hotseat'] as int,
      recent: readList(json['recent'], BattleRecord._fromJson).toList(),
    );
  }

  Future<void> save(MatchController controller) async {
    final log = controller.log;
    final winner = controller.winner;
    if (winner == null) {
      // Short-lived local checkpoints need no per-move gzip on web.
      await store.put('$_key.active', jsonEncode(log.toJson()));
      return;
    }
    final sheet = await stats();
    final setup = log.setup;
    if (!sheet.recent.any((r) => r.id == setup.matchId)) {
      final record = BattleRecord._(
        setup.matchId,
        setup.mode,
        setup.a.faction,
        setup.b.faction,
        winner,
        controller.view(Side.a).turn,
        log.code,
      );
      final practice = setup.mode == MatchMode.practice;
      await store.put(
        _key,
        canonicalJson({
          'wins': sheet.wins + (practice && winner == Side.a ? 1 : 0),
          'losses': sheet.losses + (practice && winner == Side.b ? 1 : 0),
          'hotseat': sheet.hotseat + (practice ? 0 : 1),
          'recent': [
            record,
            ...sheet.recent.take(9),
          ].map((r) => r._toJson()).toList(),
        }),
      );
    }
    await discardPending();
  }
}
