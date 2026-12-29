part of 'lan_io.dart';

final class _Fault implements Exception {
  const _Fault(this.code, {this.fatal = false});
  final String code;
  final bool fatal;
}

void _check(bool ok, String code, {bool fatal = false}) {
  if (!ok) throw _Fault(code, fatal: fatal);
}

final class _Rate {
  final _clock = Stopwatch()..start();
  int _at = 0;
  double _credit = 32;
  bool take() {
    final now = _clock.elapsedMilliseconds;
    _credit = min(32.0, _credit + (now - _at) * .008);
    _at = now;
    if (_credit < 1) return false;
    _credit--;
    return true;
  }
}

final class _Link {
  _Link(this.socket);
  final WebSocket socket;
  final rate = _Rate();
  Timer? timeout;
  Side? seat;
  bool verified = false;
  void send(Json message) {
    if (socket.readyState == WebSocket.open) socket.add(jsonEncode(message));
  }
}

final class _Binding {
  _Binding(String key, this.art) : hash = digestOf(key);
  final String hash;
  String art;
  Deck? deck, nextDeck;
}

typedef _Offer = ({
  Side actor,
  String id,
  ActionEnvelope envelope,
  Outcome after,
});

/// LAN mirrors the Worker wire protocol. Because a pack is present on the
/// native host, the room can additionally verify proposals with an ordinary
/// MatchController. No costs, combat effects or turn rules live in this file.
final class _Relay {
  _Relay(this.pack, RoomTicket host)
    : code = host.code,
      _a = _Binding(
        host.authenticate(Admission.create, pack)['key'] as String,
        pack.cosmeticHash,
      );
  final KPack pack;
  final String code;
  final _Binding _a;
  _Binding? _b;
  final _clients = <_Link>{};
  final _votes = <Side>{};
  final _random = Random.secure();
  Side _first = Side.a;
  int _round = 0;
  MatchController? _game;
  _Offer? _pending;
  bool _begun = false, _closed = false;
  bool get full => _closed || _clients.length >= 8;
  bool get open => !_closed && _b == null && _peer(Side.a) != null;
  bool get _different => _b != null && _b!.art != _a.art;
  Iterable<_Link> get _players => _clients.where((c) => c.seat != null);
  List<String> get _connected => [for (final c in _players) c.seat!.name];
  _Link? _peer(Side seat) => _players.where((c) => c.seat == seat).firstOrNull;
  _Binding _owner(Side seat) => seat == Side.a ? _a : _b!;
  // Publish only the faction of a confirmed opponent. Keep the old lineup
  // intact until both players have confirmed the next game.
  Json _choices(Side seat) {
    Deck? picked(Side s) =>
        _votes.contains(s) ? _owner(s).nextDeck ?? _owner(s).deck : null;
    return {
      'votes': [for (final s in _votes) s.name],
      'next': {
        'ready': {for (final s in Side.values) s.name: picked(s)?.faction},
        'deck': picked(seat)?.toJson(),
      },
    };
  }

  void attach(WebSocket socket) {
    final client = _Link(socket);
    _clients.add(client);
    client.timeout = Timer(
      const Duration(seconds: 12),
      () => _drop(client, 'timeout'),
    );
    socket.pingInterval = const Duration(seconds: 28);
    socket.listen(
      (Object? raw) => _message(client, raw),
      onDone: () => _drop(client, null),
      onError: (Object _) => _drop(client, null),
    );
  }

  void _drop(_Link c, String? reason) {
    if (!_clients.remove(c)) return;
    c.timeout?.cancel();
    if (reason != null) c.send({'t': 'error', 'code': reason, 'fatal': true});
    unawaited(
      c.socket.close(reason == null ? 1000 : 4000).catchError((Object _) {}),
    );
    if (_closed || c.seat == null) return;
    if (_game == null) {
      _lobby();
    } else {
      _pause();
    }
  }

  void _send(Json data) {
    for (final c in _players) {
      c.send(data);
    }
  }

  void _message(_Link c, Object? raw) {
    if (_closed || !_clients.contains(c)) return;
    try {
      _check(c.rate.take(), 'rate', fatal: true);
      if (raw == 'ping') {
        c.socket.add('pong');
        return;
      }
      if (raw is! String ||
          raw.length > maxFrameBytes ||
          utf8.encode(raw).length > maxFrameBytes) {
        throw const _Fault('size', fatal: true);
      }
      final data = asJson(jsonDecode(raw));
      if (c.seat == null) {
        _login(c, data);
      } else {
        _handle(c, data);
      }
    } catch (e) {
      final code = e is _Fault
          ? e.code
          : e is InvalidDeck
          ? 'deck'
          : 'invalid';
      if (c.seat == null || e is _Fault && e.fatal) {
        _drop(c, code);
      } else {
        c.send({'t': 'error', 'code': code});
      }
    }
  }

  void _login(_Link c, Json data) {
    _check(
      data['t'] == 'open' &&
          data['v'] == roomProtocol &&
          data['protocol'] == protocolVersion,
      'protocol',
    );
    _check(data['rulesRevision'] == battleRulesRevision, 'rules');
    _check(data['rulesHash'] == pack.networkRulesHash, 'pack');
    final key = data['key'] as String;
    final art = data['cosmeticHash'] as String;
    final op = Admission.values.byName(data['op'] as String);
    _check(
      data['code'] == code && hexHash.hasMatch(key) && hexHash.hasMatch(art),
      'auth',
    );
    final digest = digestOf(key);
    final Side seat;
    if (digest == _a.hash) {
      seat = Side.a;
    } else if (digest == _b?.hash) {
      seat = Side.b;
    } else {
      _check(op != Admission.resume, 'auth');
      _check(open && op == Admission.join, 'full');
      _b = _Binding(key, art);
      seat = Side.b;
    }
    final old = _peer(seat);
    if (old != null) _drop(old, 'replaced');
    c.timeout?.cancel();
    c.seat = seat;
    _owner(seat).art = art;
    c.send({'t': 'welcome', 'v': roomProtocol, 'seat': seat.name});
    if (_game == null) {
      _lobby();
    } else {
      _pause();
      _sync(c);
    }
  }

  void _lobby() {
    for (final c in _players) {
      c.send({
        't': 'lobby',
        'round': _round,
        'connected': _connected,
        'different': _different,
        'ready': {'a': _a.deck?.faction, 'b': _b?.deck?.faction},
        'deck': _owner(c.seat!).deck?.toJson(),
      });
    }
  }

  void _pause() {
    _pending = null;
    _send({'t': 'pause', 'connected': _connected});
  }

  Json get _head {
    final g = _game!;
    return {
      'matchId': g.matchId,
      'sequence': g.revision,
      'active': g.active.name,
      'winner': g.winner?.name,
      'hash': g.stateHash,
    };
  }

  void _sync(_Link c) {
    c.verified = false;
    final log = _game!.log;
    c.send({
      't': 'sync',
      'round': _round,
      'setup': {...log.setup.toJson(), 'first': _first.name},
      'actions': log.actions.map((e) => e.toJson()).toList(),
      'head': _begun ? _head : null,
      'different': _different,
      ..._choices(c.seat!),
    });
  }

  void _reset() {
    final old = _game;
    if (old != null) unawaited(old.close());
    _game = null;
    _begun = false;
    _pending = null;
    _votes.clear();
    _a.nextDeck = null;
    _b?.nextDeck = null;
  }

  void _start() {
    _check(
      _players.length == 2 && _a.deck != null && _b?.deck != null,
      'ready',
    );
    _a.deck = _a.nextDeck ?? _a.deck;
    _b!.deck = _b!.nextDeck ?? _b!.deck;
    _reset();
    _first = _round++ == 0 ? Side.values[_random.nextInt(2)] : _first.other;
    _game = MatchController.start(
      pack,
      Lineup(
        a: _a.deck!,
        b: _b!.deck!,
        mode: MatchMode.online,
        seed: 1 + _random.nextInt(XorShift32.mask),
        first: _first,
      ),
    );
    for (final c in _players) {
      _sync(c);
    }
  }

  void _hello(_Link c, Json data) {
    final game = _game!;
    final hello = MatchHello.fromJson(asJson(data['hello']));
    final check = game.hello.compare(hello);
    _check(!c.verified, 'duplicate');
    _check(
      (check == Handshake.compatible || check == Handshake.appearanceDiffers) &&
          data['sequence'] == game.revision &&
          data['active'] == game.active.name &&
          data['winner'] == game.winner?.name &&
          hello.cosmeticHash == _owner(c.seat!).art,
      'desync',
      fatal: true,
    );
    c.verified = true;
    if (_players.length != 2 || !_players.every((p) => p.verified)) {
      c.send({'t': 'pause', 'connected': _connected});
      return;
    }
    _begun = true;
    for (final p in _players) {
      p.send({
        't': 'live',
        'round': _round,
        'head': _head,
        ..._choices(p.seat!),
        'peer': {
          ...game.hello.toJson(),
          'cosmeticHash': _owner(p.seat!.other).art,
        },
      });
    }
  }

  void _handle(_Link c, Json data) {
    final seat = c.seat!;
    final t = data['t'];
    final game = _game;
    if (t == 'sync') {
      if (game == null) {
        _lobby();
      } else {
        _pause();
        _sync(c);
      }
      return;
    }
    _check(data['round'] == _round, 'round');
    if (t == 'leave') {
      _check(game == null || game.winner != null, 'playing');
      if (seat == Side.a || game?.winner != null) {
        unawaited(close());
      } else {
        _reset();
        _b = null;
        _a.deck = null;
        _drop(c, null);
      }
      return;
    }
    if (game == null) {
      if (t == 'ready') {
        final deck = data['deck'] == null
            ? null
            : Deck.fromJson(asJson(data['deck']));
        deck?.validate(pack.rules);
        _owner(seat).deck = deck;
        _lobby();
      } else {
        _check(t == 'start' && seat == Side.a, 'host');
        _start();
      }
      return;
    }
    if (t == 'refuse' && !_begun) {
      _send({'t': 'error', 'code': 'deck'});
      _reset();
      _a.deck = _b!.deck = null;
      _lobby();
      return;
    }
    if (t == 'hello') {
      _hello(c, data);
      return;
    }
    final peer = _peer(seat.other);
    _check(_begun && c.verified && peer?.verified == true, 'paused');
    if (t == 'again') {
      _check(game.winner != null && data['yes'] is bool, 'playing');
      if (_votes.contains(seat) == data['yes']) return;
      if (data['yes'] == true) {
        final deck = data.containsKey('deck')
            ? Deck.fromJson(asJson(data['deck']))
            : _owner(seat).deck!;
        deck.validate(pack.rules);
        _owner(seat).nextDeck = deck;
        _votes.add(seat);
      } else {
        _owner(seat).nextDeck = null;
        _votes.remove(seat);
      }
      if (_votes.length == 2) {
        _start();
      } else {
        for (final player in _players) {
          player.send({
            't': 'votes',
            'round': _round,
            ..._choices(player.seat!),
          });
        }
      }
      return;
    }
    if (t == 'offer') {
      final raw = asJson(data['envelope']);
      _check(raw['protocol'] == protocolVersion, 'protocol');
      final e = readEnvelope(raw);
      _check(e.playerId == seat, 'actor');
      _check(e.matchId == game.matchId, 'match');
      _check(e.sequence > game.revision, 'duplicate');
      _check(e.sequence == game.revision + 1, 'sequence');
      _check(e.beforeHash == game.stateHash, 'hash');
      _check(game.winner == null, 'finished');
      _check(game.active == seat || e.action is Resign, 'actor');
      _check(
        e.sequence < maxMoves || e.sequence == maxMoves && e.action is Resign,
        'limit',
      );
      _check(_pending == null, 'busy');
      final after = readOutcome(asJson(data['after']));
      _check(game.preview(e) == after, 'illegal');
      final id = newKey().substring(0, 32);
      _pending = (actor: seat, id: id, envelope: e, after: after);
      peer!.send({
        't': 'offer',
        'id': id,
        'round': _round,
        'envelope': e.toJson(),
        'after': outcomeJson(after),
      });
      return;
    }
    _check(t == 'ack' || t == 'reject', 'invalid');
    final pending = _pending;
    if (pending == null || pending.actor == seat || pending.id != data['id']) {
      throw const _Fault('stale');
    }
    if (t == 'reject' || pending.after != readOutcome(asJson(data['after']))) {
      _pending = null;
      _send({'t': 'error', 'code': 'desync'});
      return;
    }
    _pending = null;
    final envelope = pending.envelope;
    // LocalLoopbackTransport synchronously echoes through the same controller.
    unawaited(game.dispatch(envelope.playerId, envelope.action));
    _check(
      game.revision == envelope.sequence &&
          game.stateHash == pending.after.hash,
      'desync',
      fatal: true,
    );
    _send({
      't': 'commit',
      'round': _round,
      'envelope': envelope.toJson(),
      'after': outcomeJson(pending.after),
    });
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final c in _clients.toList()) {
      _drop(c, 'closed');
    }
    _reset();
  }
}
