import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/core.dart';
import '../deck/deck.dart';
import '../pack/kpack.dart';
import '../state/friend_vault.dart';
import '../state/match_controller.dart';
import '../state/session.dart';
import 'envelope.dart';
import 'room_protocol.dart';
import 'socket_web.dart' if (dart.library.io) 'socket_io.dart';
import 'transport.dart';

enum RoomStatus { connecting, lobby, checking, waiting, live, offline, failed }

/// Only commits enter MatchController.incoming. Socket failures also release a
/// dispatch waiting for an echo. Replacing a controller does not close the room.
final class _RoomTransport implements MatchTransport {
  _RoomTransport(this._offer);
  final void Function(ActionEnvelope) _offer;
  final _echo = StreamController<ActionEnvelope>.broadcast(sync: true);

  @override
  Stream<ActionEnvelope> get incoming => _echo.stream;
  @override
  Future<void> send(ActionEnvelope envelope) async => _offer(envelope);
  void commit(ActionEnvelope envelope) => _echo.add(envelope);
  void abort() {
    if (!_echo.isClosed) _echo.addError(StateError('Unconfirmed action'));
  }

  @override
  Future<void> close() => _echo.close();
}

/// The same state machine connects a native host, native guest and web guest.
/// No sockets or timers are created until the player explicitly enters a room.
final class RoomClient {
  RoomClient(
    this.pack,
    this.vault,
    this.ticket,
    this._admission, {
    WebSocketChannel Function(Uri)? dial,
    this.autoRetry = true,
  }) : _dial = dial ?? openSocket;

  final KPack pack;
  final FriendVault vault;
  RoomTicket ticket;
  final Admission _admission;
  final bool autoRetry;
  final WebSocketChannel Function(Uri) _dial;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  RoomStatus status = RoomStatus.connecting;
  String? problem;
  bool different = false, saveFailed = false;
  Set<Side> connected = {}, votes = {};
  Map<Side, String?> ready = {};
  Deck? selected, roundDeck;
  bool canSwap = false;
  bool get betweenRounds => session?.finished == true;
  int round = 0;
  Side? get seat => ticket.seat;
  PlaySession? session;
  bool get canStart =>
      seat == Side.a &&
      status == RoomStatus.lobby &&
      connected.length == 2 &&
      Side.values.every((s) => ready[s] != null);
  bool get live => status == RoomStatus.live;
  bool get closed => _closed;
  String? get stateHash => _game?.stateHash;
  int get sequence => _game?.revision ?? 0;
  MatchController? _game;
  _RoomTransport? _wire;
  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _subscription;
  Future<void> _writes = Future.value();
  Timer? _watchdog, _retry, _pulse;
  int _attempts = 0, _epoch = 0;
  bool _closed = false, _welcomed = false;
  int _lastSeen = 0;
  ActionEnvelope? _sent;

  void _notify() {
    if (!_closed) _changes.add(null);
  }

  void _save(Future<void> Function() work) {
    _writes = _writes.then((_) => work()).catchError((Object _) {
      saveFailed = true;
      _notify();
    });
  }

  void _timeout() {
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 14), () => _lost('timeout'));
  }

  Future<void> connect() async {
    if (_closed) return;
    _detach();
    final current = _epoch;
    status = RoomStatus.connecting;
    problem = null;
    _notify();
    _timeout();
    try {
      final channel = _socket = _dial(ticket.uri);
      _subscription = channel.stream.listen(
        (Object? message) {
          if (current == _epoch) _receive(message);
        },
        onError: (Object _) {
          if (current == _epoch) _lost('network');
        },
        onDone: () {
          if (current == _epoch) _lost('network');
        },
      );
      await channel.ready;
      if (current != _epoch) return;
      _lastSeen = DateTime.now().millisecondsSinceEpoch;
      _pulse = Timer.periodic(const Duration(seconds: 22), (_) {
        if (DateTime.now().millisecondsSinceEpoch - _lastSeen > 55000) {
          _lost('timeout');
        } else {
          try {
            channel.sink.add('ping');
          } catch (_) {
            _lost('network');
          }
        }
      });
      _send(
        ticket.authenticate(seat == null ? _admission : Admission.resume, pack),
      );
    } catch (_) {
      if (current == _epoch) _lost('network');
    }
  }

  void _abort() {
    _watchdog?.cancel();
    _wire?.abort();
    _sent = null;
  }

  void _detach() {
    _epoch++;
    _welcomed = false;
    _abort();
    _pulse?.cancel();
    _retry?.cancel();
    final socket = _socket;
    _socket = null;
    final sub = _subscription;
    _subscription = null;
    if (socket != null) unawaited(_shutdown(socket, sub));
  }

  static Future<void> _shutdown(
    WebSocketChannel socket,
    StreamSubscription<dynamic>? sub,
  ) async {
    try {
      await socket.sink.close(1000).timeout(const Duration(seconds: 2));
    } catch (_) {
      /* A disconnected socket may already be gone. */
    }
    try {
      await sub?.cancel();
    } catch (_) {}
  }

  void _lost(String why, {bool fatal = false}) {
    if (_closed) return;
    _detach();
    problem = why;
    connected = {};
    status = fatal ? RoomStatus.failed : RoomStatus.offline;
    if (!fatal && autoRetry && seat != null) {
      final wait = 1 << _attempts.clamp(0, 4);
      _attempts++;
      _retry = Timer(Duration(seconds: wait), connect);
    }
    if (fatal &&
        seat != null &&
        const {'closed', 'expired', 'missing', 'auth'}.contains(why)) {
      final old = ticket;
      _save(() => vault.remember(old, forget: true));
    }
    _notify();
  }

  void _send(Json data) {
    if (_closed || _socket == null) return;
    try {
      _socket!.sink.add(jsonEncode(data));
    } catch (_) {
      _lost('network');
    }
  }

  void _command(String type, [Json fields = const {}]) =>
      _send({'t': type, 'round': round, ...fields});

  void setReady(Deck? deck) {
    if (status != RoomStatus.lobby) return;
    deck?.validate(pack.rules);
    problem = null;
    _command('ready', {'deck': deck?.toJson()});
  }

  void start() {
    if (canStart) _command('start');
  }

  void again(bool yes, {Deck? deck}) {
    if (!live || !betweenRounds || votes.contains(seat) == yes) return;
    if (deck != null) {
      if (!canSwap || !yes) throw StateError('Cannot change lineup');
      deck.validate(pack.rules);
    }
    problem = null;
    _command('again', {'yes': yes, if (deck != null) 'deck': deck.toJson()});
  }

  void resync() {
    if (_closed || !_welcomed) return;
    _abort();
    status = RoomStatus.checking;
    _timeout();
    _command('sync');
    _notify();
  }

  void _offer(ActionEnvelope envelope) {
    final after = _game?.preview(envelope);
    if (!live || _sent != null || envelope.playerId != seat || after == null) {
      throw StateError('Action was not admitted');
    }
    _sent = envelope;
    _timeout();
    _command('offer', {
      'envelope': envelope.toJson(),
      'after': outcomeJson(after),
    });
  }

  Set<Side> _seats(Object? value) =>
      strings(value).map(Side.values.byName).toSet();

  static bool _matches(MatchController game, Json head) =>
      game.matchId == head['matchId'] &&
      game.revision == head['sequence'] &&
      (hash: game.stateHash, active: game.active, winner: game.winner) ==
          readOutcome(head);

  void _lobby(Json data) {
    _abort();
    _clearGame();
    round = data['round'] as int;
    connected = _seats(data['connected']);
    different = data['different'] as bool;
    final accepted = asJson(data['ready']);
    ready = {for (final s in Side.values) s: accepted[s.name] as String?};
    selected = data['deck'] == null
        ? null
        : Deck.fromJson(asJson(data['deck']));
    selected?.validate(pack.rules);
    votes = {};
    status = RoomStatus.lobby;
  }

  void _choices(Json data) {
    votes = _seats(data['votes']);
    // Older hosts understand a vote to replay only the previous decks.
    canSwap = data['next'] != null;
    final next = canSwap ? asJson(data['next']) : null;
    final factions = next == null ? null : asJson(next['ready']);
    ready = {for (final s in Side.values) s: factions?[s.name] as String?};
    selected = next?['deck'] == null
        ? null
        : Deck.fromJson(asJson(next!['deck']));
    selected?.validate(pack.rules);
    if (canSwap &&
        (votes.contains(seat) != (selected != null) ||
            Side.values.any((s) => votes.contains(s) != (ready[s] != null)) ||
            ready[seat] != selected?.faction)) {
      throw const FormatException('choices');
    }
  }

  void _sync(Json data) {
    _abort();
    status = RoomStatus.checking;
    _timeout();
    final incomingRound = data['round'] as int;
    final previous = _game;
    if (incomingRound < round) throw const FormatException('round');
    final head = data['head'] == null ? null : asJson(data['head']);
    final raw = data['actions'] as List<Object?>;
    if (raw.length > maxMoves || (head == null && raw.isNotEmpty)) {
      throw const FormatException('length');
    }
    final lineup = Lineup.fromJson(asJson(data['setup']));
    if (lineup.mode != MatchMode.online) throw const FormatException('mode');
    try {
      for (final deck in [lineup.a, lineup.b]) {
        deck.validate(pack.rules);
      }
    } on InvalidDeck {
      if (head != null) rethrow;
      _send({'t': 'refuse', 'round': incomingRound});
      return;
    }
    final actions = raw.map(readEnvelope).toList();
    // A server may catch us up. It may never roll back an acknowledged prefix.
    if (previous != null && incomingRound == round) {
      if (previous.matchId != lineup.matchId ||
          actions.length < previous.revision ||
          (actions.length == previous.revision
              ? head != null && head['hash'] != previous.stateHash
              : actions[previous.revision].beforeHash != previous.stateHash)) {
        throw const FormatException('rollback');
      }
    }
    final wire = _RoomTransport(_offer);
    final game = head == null
        ? MatchController.start(pack, lineup, transport: wire)
        : MatchController.resume(
            pack,
            MatchLog(
              setup: lineup,
              rulesHash: pack.rulesHash,
              actions: actions,
              finalHash: head['hash'] as String,
            ),
            transport: wire,
          );
    if (head != null && !_matches(game, head)) {
      unawaited(game.close());
      throw const FormatException('head');
    }
    _clearGame();
    _game = game;
    _wire = wire;
    round = incomingRound;
    roundDeck = seat == Side.a ? lineup.a : lineup.b;
    different = data['different'] as bool;
    _choices(data);
    session = PlaySession.online(
      pack,
      game,
      seat!,
      rememberOpening: (choice) {
        if (!identical(_game, game)) return;
        _storeOpening((round: round, matchId: game.matchId, choice: choice));
      },
    );
    _command('hello', {
      'hello': game.hello.toJson(),
      'sequence': game.revision,
      'active': game.active.name,
      'winner': game.winner?.name,
    });
    _archive();
  }

  void _storeOpening(OpeningLock? lock) {
    final updated = ticket = ticket.withOpening(lock);
    _save(() => vault.remember(updated));
  }

  void _live(Json data) {
    final game = _game!;
    final verification = game.hello.compare(
      MatchHello.fromJson(asJson(data['peer'])),
    );
    if ((verification != Handshake.compatible &&
            verification != Handshake.appearanceDiffers) ||
        !_matches(game, asJson(data['head']))) {
      throw const FormatException('hello');
    }
    _watchdog?.cancel();
    different = verification == Handshake.appearanceDiffers;
    connected = Side.values.toSet();
    _choices(data);
    status = RoomStatus.live;
    problem = null;
    final lock = ticket.opening;
    if (lock != null &&
        (lock.round != round ||
            lock.matchId != game.matchId ||
            !session!.restoreOpening(lock.choice))) {
      _storeOpening(null);
    }
  }

  void _review(Json data) {
    final envelope = readEnvelope(data['envelope']);
    final after = _game?.preview(envelope);
    if (!live ||
        envelope.playerId == seat ||
        after == null ||
        after != readOutcome(asJson(data['after']))) {
      _command('reject', {'id': data['id']});
      return;
    }
    _command('ack', {'id': data['id'], 'after': outcomeJson(after)});
  }

  void _commit(Json data) {
    final game = _game!;
    final envelope = readEnvelope(data['envelope']);
    if (envelope.matchId == game.matchId &&
        envelope.sequence <= game.revision) {
      if (envelope.sequence > 0 &&
          canonicalJson(game.log.actions[envelope.sequence - 1].toJson()) ==
              canonicalJson(envelope.toJson())) {
        return;
      }
      throw const FormatException('duplicate');
    }
    final after = readOutcome(asJson(data['after']));
    if (!live ||
        game.preview(envelope) != after ||
        envelope.playerId == seat &&
            canonicalJson(_sent?.toJson()) !=
                canonicalJson(envelope.toJson())) {
      resync();
      return;
    }
    _watchdog?.cancel();
    _sent = null;
    _wire!.commit(envelope);
    if (game.revision != envelope.sequence || game.stateHash != after.hash) {
      resync();
      return;
    }
    if (ticket.opening != null &&
        (game.phase != Phase.mulligan || envelope.playerId == seat)) {
      _storeOpening(null);
    }
    _archive();
  }

  void _archive() {
    final game = _game;
    if (game == null || game.winner == null) return;
    final bound = ticket;
    _save(() => vault.finish(game, bound));
  }

  void _receive(Object? raw) {
    _lastSeen = DateTime.now().millisecondsSinceEpoch;
    if (raw == 'pong') return;
    try {
      if (raw is! String || raw.length > 1536 * 1024) {
        throw const FormatException('size');
      }
      final data = asJson(jsonDecode(raw));
      final type = data['t'];
      if (type == 'error') {
        final code = data['code'] as String;
        if (data['fatal'] == true) {
          _lost(code, fatal: true);
          return;
        }
        _abort();
        problem = code;
        if (_game != null &&
            const {
              'hash',
              'sequence',
              'stale',
              'duplicate',
              'round',
            }.contains(code)) {
          resync();
        }
        _notify();
        return;
      }
      if (type == 'welcome') {
        final bound = Side.values.byName(data['seat'] as String);
        if (_welcomed ||
            data['v'] != roomProtocol ||
            seat != null && bound != seat) {
          throw const FormatException('identity');
        }
        _welcomed = true;
        _attempts = 0;
        ticket = ticket.bind(bound);
        final assigned = ticket;
        _save(() => vault.remember(assigned));
        _timeout();
        return;
      }
      if (!_welcomed) throw const FormatException('auth');
      if (!const {'sync', 'lobby', 'pause'}.contains(type) &&
          data['round'] != round) {
        throw const FormatException('round');
      }
      switch (type) {
        case 'lobby':
          _lobby(data);
        case 'sync':
          _sync(data);
        case 'pause':
          _abort();
          connected = _seats(data['connected']);
          status = RoomStatus.waiting;
        case 'live':
          _live(data);
        case 'offer':
          _review(data);
        case 'commit':
          _commit(data);
        case 'votes':
          _choices(data);
        default:
          throw const FormatException('message');
      }
      _notify();
    } catch (_) {
      _lost('desync', fatal: true);
    }
  }

  void _clearGame() {
    final old = _game;
    session = null;
    roundDeck = null;
    canSwap = false;
    _game = null;
    _wire = null;
    if (old != null) unawaited(old.close());
  }

  Future<void> close({bool leave = false}) async {
    if (_closed) return _writes;
    if (leave && seat != null) {
      if (_welcomed) _command('leave');
      final assigned = ticket;
      _save(() => vault.remember(assigned, forget: true));
    }
    _closed = true;
    _detach();
    _clearGame();
    await _changes.close();
    await _writes;
  }
}
