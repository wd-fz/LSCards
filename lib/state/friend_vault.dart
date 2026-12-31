import 'dart:convert';

import '../core/core.dart';
import '../network/room_protocol.dart';
import '../pack/kpack.dart';
import 'match_controller.dart';
import 'store.dart';

final class FriendRecord {
  const FriendRecord(
    this.seat,
    this.winner,
    this.turns,
    this.local,
    this.code, {
    this.a,
    this.b,
    this.date,
    this.cards = const [],
  });
  final String? a, b, date;
  final List<String> cards;
  final Side seat, winner;
  final bool local;
  final int turns;
  final String code;
  bool get won => seat == winner;

  factory FriendRecord._fromJson(Json value) => FriendRecord(
    Side.values.byName(value['seat'] as String),
    Side.values.byName(value['winner'] as String),
    value['turns'] as int,
    value['local'] as bool,
    value['code'] as String,
    a: value['a'] as String?,
    b: value['b'] as String?,
    date: value['date'] as String?,
    cards:
        (value['cards'] as List?)?.whereType<String>().take(5).toList() ??
        const [],
  );
  Json _toJson() => {
    'seat': seat.name,
    'winner': winner.name,
    'turns': turns,
    'local': local,
    'code': code,
    if (a != null) 'a': a,
    if (b != null) 'b': b,
    if (date != null) 'date': date,
    if (cards.isNotEmpty) 'cards': cards,
  };
}

typedef FriendStats = ({int wins, int losses, List<FriendRecord> recent});

/// Scoped by mod slot *and* rules. No local campaign checkpoint is ever
/// cleared or modified. Resume tickets do not go into a replay or a backup.
final class FriendVault {
  FriendVault(this._store, this._pack);
  final KPack _pack;
  final LocalStore _store;
  static String _key(String hash) => 'friends.v1.$hash';
  late final _prefix = _key(_pack.rulesHash);
  Future<List<RoomTicket>> tickets() => ticketsFor(_store, _pack.rulesHash);

  static Future<List<RoomTicket>> ticketsFor(
    LocalStore store,
    String hash,
  ) async {
    final raw = await store.get('${_key(hash)}.tickets');
    if (raw == null) return [];
    try {
      return readList(jsonDecode(raw), RoomTicket.restore).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> remember(RoomTicket ticket, {bool forget = false}) async {
    // A native host only lives for this process. It has no external server
    // to reconnect to once the listener is closed.
    if (ticket.local && ticket.seat == Side.a) return;
    final items = await tickets();
    items.removeWhere((t) => ticket.local == t.local && ticket.code == t.code);
    if (!forget) items.insert(0, ticket);
    if (items.isEmpty) {
      await _store.remove('$_prefix.tickets');
    } else {
      await _store.put(
        '$_prefix.tickets',
        jsonEncode(items.take(6).map((t) => t.forLocalStorage()).toList()),
      );
    }
  }

  Future<FriendStats> stats() async {
    var data = await _store.get('$_prefix.results');
    // Previous results remain viewable. A ticket can only resume under
    // the exact rules with which it was issued.
    for (final edition in [
      _pack.beforeRally,
      _pack.beforeSupport,
      _pack.beforeReinforcements,
      _pack.beforeConvert,
      _pack.beforeCounters,
    ]) {
      if (data != null) break;
      if (edition == null) continue;
      data = await _store.get('friends.v1.${edition.rulesHash}.results');
    }
    if (data == null) return (wins: 0, losses: 0, recent: <FriendRecord>[]);
    final j = asJson(jsonDecode(data));
    return (
      wins: j['wins'] as int,
      losses: j['losses'] as int,
      recent: readList(j['recent'], FriendRecord._fromJson).toList(),
    );
  }

  Future<void> finish(MatchController game, RoomTicket ticket) async {
    final log = game.log;
    if (log.setup.mode != MatchMode.online || game.winner == null) {
      throw StateError('Expected a finished friend match');
    }
    final sheet = await stats();
    if (sheet.recent.any(
      (r) => MatchLog.decode(r.code).setup.matchId == game.matchId,
    )) {
      return;
    }
    final entry = FriendRecord(
      ticket.seat!,
      game.winner!,
      game.view(ticket.seat!).turn,
      ticket.local,
      log.code,
      cards: game.recentCards,
      a: log.setup.a.faction,
      b: log.setup.b.faction,
      date: DateTime.now().toIso8601String().substring(0, 10),
    );
    await _store.put(
      '$_prefix.results',
      jsonEncode({
        'wins': sheet.wins + (entry.won ? 1 : 0),
        'losses': sheet.losses + (entry.won ? 0 : 1),
        'recent': [
          entry,
          ...sheet.recent.take(9),
        ].map((r) => r._toJson()).toList(),
      }),
    );
  }
}
