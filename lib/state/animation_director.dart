import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../core/core.dart';

/// Serializes presentation only. The legal state has already advanced on the
/// controller. Skipping completes the same transaction without replaying it.
final class AnimationDirector extends ChangeNotifier {
  AnimationDirector(TickerProvider vsync)
    : _clock = AnimationController(
        vsync: vsync,
        animationBehavior: AnimationBehavior.preserve,
      );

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
      case EventType.control:
        if (actor == null || e.slot == null || e.side == null) return pieces;
        return insertInLine(
          pieces,
          actor
              .copyWith(
                owner: e.side,
                lane: e.code == Lane.front.name ? Lane.front : Lane.support,
                slot: e.slot,
                links: const {},
                fresh: false,
                moved: false,
                attacks: 0,
              )
              .forViewer(next?.side ?? e.side!),
        );
      case EventType.unmask:
        if (actor == null || rules == null || e.cardId == null) return pieces;
        final shown =
            e.exposed ??
            (actor.masked
                ? Piece.deploy(
                    actor.uid,
                    actor.owner,
                    rules[e.cardId!],
                    actor.slot,
                    fresh: false,
                  ).copyWith(lane: actor.lane)
                : actor);
        return [
          for (final u in pieces)
            u.uid == shown.uid
                ? shown.copyWith(
                    traits: shown.traits.difference({Trait.covert}),
                  )
                : u,
        ];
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
        if (e.source == null || e.slot == null || e.side == null) {
          return pieces;
        }
        // 不从本次动作结束后的明牌倒推部署时的身份。即使同一步内翻面
        // 或离场，也要依照事件顺序先插入一张牌背。
        final known =
            e.cardId ??
            (next?.side == e.side ? next?.piece(e.source!)?.cardId : null);
        final unit = known == null || known == Piece.hiddenId
            ? Piece.hidden(e.source!, e.side!, e.slot!)
            : rules == null
            ? next?.piece(e.source!)?.copyWith(slot: e.slot)
            : Piece.deploy(e.source!, e.side!, rules[known], e.slot!);
        return unit == null ? pieces : insertInLine(pieces, unit);
      case EventType.death:
      case EventType.recall:
        final uid = e.type == EventType.recall ? e.target : e.source;
        return compactLines(pieces.where((p) => p.uid != uid));
      case EventType.suppress:
        if (rules == null) return pieces;
        return [
          for (final p in pieces)
            p.uid == e.target && !p.masked ? p.suppress(rules[p.cardId]) : p,
        ];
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
            if (p.uid != e.target || p.masked)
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
    EventType.control => 365,
    EventType.unmask => 260,
    EventType.morale || EventType.intel => 575,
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
    bool quick = false,
    bool reduce = false,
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
        final reveal =
            from != null &&
            e.side == from.side.other &&
            (e.type == EventType.order || e.type == EventType.reveal) &&
            e.cardId != null;
        if (instant || reduce && !reveal || duration(e) == 0) continue;
        final start = _from = _to;
        if (start != null) _to = _stage(start, e, next, rules);
        _clock.duration = Duration(
          milliseconds: (reveal ? 900 : duration(e)) ~/ (quick ? 2 : 1),
        );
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

  void next() {
    if (_clock.isAnimating) _clock.stop(canceled: false);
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
