import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../core/core.dart';

/// Serializes presentation only. The legal state has already advanced on the
/// controller. Skipping completes the same transaction without replaying it.
final class AnimationDirector extends ChangeNotifier {
  AnimationDirector(TickerProvider vsync)
    : _clock = AnimationController(vsync: vsync) {
    _clock.addListener(notifyListeners);
  }

  final AnimationController _clock;
  final _gone = <int>{};
  final _arrived = <int>{};
  final _moved = <int>{};
  GameEvent? _event;
  bool _locked = false, _skip = false, _disposed = false;
  PlayerView? _next;

  GameEvent? get event => _event;
  bool get locked => _locked;
  double get progress => _clock.value;

  Iterable<Piece> visiblePieces(PlayerView current) sync* {
    final next = _next;
    if (next == null || !_locked) {
      yield* current.pieces;
      return;
    }
    for (final piece in current.pieces) {
      if (_gone.contains(piece.uid)) continue;
      yield _moved.contains(piece.uid) ? next.piece(piece.uid) ?? piece : piece;
    }
    for (final p in next.pieces) {
      if (_arrived.contains(p.uid) && current.piece(p.uid) == null) yield p;
    }
  }

  static int duration(GameEvent e) => switch (e.type) {
    EventType.deploy => 195,
    EventType.advance => 275,
    EventType.attack => 245,
    EventType.retaliate => 160,
    EventType.damage || EventType.heal => 290,
    EventType.death => 400,
    EventType.reveal || EventType.order => 480,
    EventType.recall || EventType.capture || EventType.cancel => 200,
    EventType.turn => 145,
    EventType.buff || EventType.suppress => 170,
    EventType.secretSet => 220,
    _ => 0,
  };

  Future<void> play(
    List<GameEvent> events,
    PlayerView? next, {
    bool instant = false,
    void Function(GameEvent)? onCue,
  }) async {
    if (_locked || _disposed) {
      throw StateError('Animation director unavailable');
    }
    _locked = true;
    _skip = false;
    _next = next;
    _arrived.clear();
    _moved.clear();
    _gone.clear();
    notifyListeners();
    try {
      for (final e in events) {
        if (_skip || _disposed) break;
        _event = e;
        onCue?.call(e);
        if (instant || duration(e) == 0) continue;
        if (e.type == EventType.deploy && e.source != null) {
          _arrived.add(e.source!);
        }
        _clock.duration = Duration(milliseconds: duration(e));
        _clock.value = 0;
        notifyListeners();
        await _clock.forward().orCancel;
        if (e.type == EventType.advance && e.source != null) {
          _moved.add(e.source!);
        }
        if (e.type == EventType.death && e.source != null) _gone.add(e.source!);
        if (e.type == EventType.recall && e.target != null) {
          _gone.add(e.target!);
        }
      }
    } on TickerCanceled {
      // Explicit skip or route disposal.
    } finally {
      _event = null;
      _next = null;
      _locked = false;
      if (!_disposed) notifyListeners();
    }
  }

  void skip() {
    _skip = true;
    _clock.stop();
  }

  @override
  void dispose() {
    _disposed = true;
    _clock.dispose();
    super.dispose();
  }
}
