import 'dart:async';
import 'dart:convert';

import '../core/engine/codec.dart';
import 'envelope.dart';

/// A transport delivers the authoritative ordered stream, including echoes of
/// local actions. The controller never applies an outbound command speculatively.
abstract interface class MatchTransport {
  Stream<ActionEnvelope> get incoming;
  Future<void> send(ActionEnvelope envelope);
  Future<void> close();
}

final class LocalLoopbackTransport implements MatchTransport {
  final _wire = StreamController<ActionEnvelope>.broadcast(sync: true);

  @override
  Stream<ActionEnvelope> get incoming => _wire.stream;

  @override
  Future<void> send(ActionEnvelope envelope) async {
    if (_wire.isClosed) throw StateError('Transport closed');
    // Exercise the same serialization boundary during hotseat and AI play.
    _wire.add(
      ActionEnvelope.fromJson(
        asJson(jsonDecode(jsonEncode(envelope.toJson()))),
      ),
    );
  }

  @override
  Future<void> close() => _wire.close();
}
