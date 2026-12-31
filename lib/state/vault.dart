import 'dart:convert';

import '../core/core.dart';
import '../pack/kpack.dart';
import 'match_controller.dart';
import 'store.dart';

typedef PendingSummary = ({String faction, int turn});

final class BattleRecord {
  BattleRecord._(
    this.id,
    this.mode,
    this.a,
    this.b,
    this.winner,
    this.turns,
    this._code,
    this.date,
    this.cards,
  );

  final String id, a, b, _code;
  final Side winner;
  final MatchMode mode;
  final int turns;
  final String? date;
  final List<String> cards;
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
    j['date'] as String?,
    (j['cards'] as List?)?.whereType<String>().take(5).toList() ?? const [],
  );

  Json _toJson() => {
    'id': id,
    'mode': mode.name,
    'a': a,
    'b': b,
    'winner': winner.name,
    'turns': turns,
    'code': _code,
    if (date != null) 'date': date,
    if (cards.isNotEmpty) 'cards': cards,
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
  BattleVault(this.store, KPack pack)
    : _key = _prefix(pack.rulesHash),
      _pack = pack;
  final KPack _pack;
  final LocalStore store;
  final String _key;

  static String _prefix(String rulesHash) => 'matches.v2.$rulesHash';

  /// An inactive combination need not be reassembled just to check its save.
  static Future<bool> hasCheckpoint(LocalStore store, String rulesHash) async =>
      (await store.get('${_prefix(rulesHash)}.active'))?.isNotEmpty ?? false;

  Future<String?> _read(String suffix) async {
    final current = await store.get('$_key$suffix');
    if (current != null) return current;
    for (final prior in _pack.historicPacks) {
      final data = await store.get('matches.v2.${prior.rulesHash}$suffix');
      if (data != null) return data;
    }
    return null;
  }

  Future<PendingSummary?> summary() async {
    final raw = await store.get('$_key.summary');
    if (raw == null) return null;
    final j = asJson(jsonDecode(raw));
    if (!_pack.rules.factions.containsKey(j['faction'])) return null;
    return (faction: j['faction'] as String, turn: j['turn'] as int);
  }

  Future<bool> hasPending() async =>
      (await _read('.active'))?.isNotEmpty ?? false;
  Future<MatchLog?> pending() async {
    final code = await _read('.active');
    return code == null || code.isEmpty ? null : MatchLog.decode(code);
  }

  // 新版完成或放弃续局后，不再从旧版恢复同一份检查点。旧数据保留。
  Future<void> discardPending() async {
    await (_pack.historicPacks.isEmpty
        ? store.remove('$_key.active')
        : store.put('$_key.active', ''));
    await store.remove('$_key.summary');
  }

  Future<Statistics> stats() async {
    final data = await _read('');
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
    if (log.setup.mode == MatchMode.online) {
      throw StateError('Online matches have a separate archive');
    }
    final winner = controller.winner;
    if (winner == null) {
      // Short-lived local checkpoints need no per-move gzip on web.
      await store.put('$_key.active', jsonEncode(log.toJson()));
      await store.put(
        '$_key.summary',
        jsonEncode({
          'faction': log.setup.a.faction,
          'turn': controller.view(Side.a).turn,
        }),
      );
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
        DateTime.now().toIso8601String().substring(0, 10),
        controller.recentCards,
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
