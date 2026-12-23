import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../core/core.dart';

/// Serializes presentation only. The legal state has already advanced on the
/// controller. Skipping completes the same transaction without replaying it.
final class AnimationDirector extends ChangeNotifier {
  AnimationDirector(TickerProvider vsync)
    : _clock = AnimationController(vsync: vsync);

  final AnimationController _clock;
  GameEvent? _event;
  bool _locked = false, _skip = false, _disposed = false;
  List<Piece>? _from, _to;

  GameEvent? get event => _event;
  bool get locked => _locked;

  /// The board rebuilds the card faces only at event boundaries. The ticker
  /// drives positioning and the effect on the affected card independently.
  Animation<double> get clock => _clock.view;
  double get progress => _clock.value;

  List<Piece> before(PlayerView view) => _from ?? view.pieces;
  List<Piece> after(PlayerView view) => _to ?? view.pieces;

  List<Piece> _stage(
    List<Piece> pieces,
    GameEvent e,
    PlayerView? next,
    RuleBook? rules,
  ) {
    final actor = pieces.where((p) => p.uid == e.source).firstOrNull;
    switch (e.type) {
      case EventType.advance:
      case EventType.retreat:
        if (actor == null || e.slot == null) return pieces;
        return insertInLine(
          pieces,
          actor.copyWith(
            lane: e.type == EventType.advance ? Lane.front : Lane.support,
            slot: e.slot,
          ),
        );
      case EventType.deploy:
        if (e.source == null ||
            e.slot == null ||
            e.side == null ||
            e.cardId == null) {
          return pieces;
        }
        final unit = rules == null
            ? next?.piece(e.source!)
            : Piece.deploy(e.source!, e.side!, rules[e.cardId!], e.slot!);
        return unit == null ? pieces : insertInLine(pieces, unit);
      case EventType.death:
      case EventType.recall:
        final uid = e.type == EventType.recall ? e.target : e.source;
        return compactLines(pieces.where((p) => p.uid != uid));
      case EventType.immunity:
        return [
          for (final p in pieces)
            p.uid == e.target ? p.copyWith(immune: e.value == 1) : p,
        ];
      case EventType.link:
        if (e.source == null || e.target == null) return pieces;
        return [
          for (final p in pieces)
            if (p.uid == e.source)
              p.withLink(e.target!, e.value ?? 0)
            else if (p.uid == e.target)
              p.withLink(e.source!, e.value ?? 0)
            else
              p,
        ];
      case EventType.damage:
      case EventType.heal:
      case EventType.buff:
        final value = e.value ?? 0;
        return [
          for (final p in pieces)
            if (p.uid != e.target)
              p
            else if (e.type == EventType.buff)
              p.boost(value, e.defense ?? 0)
            else if (e.type == EventType.heal)
              p.gainDefense(value)
            else
              p.copyWith(health: p.health - value),
        ];
      default:
        return pieces;
    }
  }

  static int duration(GameEvent e) => switch (e.type) {
    EventType.deploy => 195,
    EventType.advance || EventType.retreat => 275,
    EventType.attack => 245,
    EventType.retaliate => 160,
    EventType.damage || EventType.heal => 290,
    EventType.death => 400,
    EventType.reveal || EventType.order => 480,
    EventType.recall || EventType.capture || EventType.cancel => 200,
    EventType.turn => 145,
    EventType.buff when e.code == 'mountain' || e.code == 'mobilize' => 470,
    EventType.link || EventType.immunity => 370,
    EventType.buff || EventType.suppress || EventType.pin => 240,
    EventType.credits when (e.value ?? 0) > 0 => 360,
    EventType.secretSet => 220,
    _ => 0,
  };

  Future<void> play(
    List<GameEvent> events,
    PlayerView? next, {
    PlayerView? from,
    RuleBook? rules,
    bool instant = false,
    void Function(GameEvent)? onCue,
  }) async {
    if (_locked || _disposed) {
      throw StateError('Animation director unavailable');
    }
    _locked = true;
    _skip = false;
    _to = from?.pieces;
    _from = _to;
    try {
      for (final e in events) {
        if (_skip || _disposed) break;
        _event = e;
        onCue?.call(e);
        if (instant || duration(e) == 0) continue;
        final start = _from = _to;
        if (start != null) _to = _stage(start, e, next, rules);
        _clock.duration = Duration(milliseconds: duration(e));
        _clock.value = 0;
        notifyListeners();
        await _clock.forward().orCancel;
      }
    } on TickerCanceled {
      // Explicit skip or route disposal.
    } finally {
      _event = null;
      _from = _to = null;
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
