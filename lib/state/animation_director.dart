import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../core/core.dart';
import 'battle_cue.dart';

part 'draw_batch.dart';

bool showCardEvent(GameEvent event) => switch (event.type) {
  EventType.reveal ||
  EventType.order => event.cardId != null && event.code != 'resume',
  _ => false,
};

/// Public feedback for one action. Private piles have neither card identities
/// nor indices in the event stream, even when playing a replay.
final class ConversionPulse {
  ConversionPulse(List<GameEvent> events) {
    for (final e in events) {
      if (e.code == 'unit' && e.source != null) {
        units.add(e.source!);
      } else if (e.side != null && (e.code == 'deck' || e.code == 'hand')) {
        final zone = (e.side!, e.code!);
        zones[zone] = (zones[zone] ?? 0) + (e.value ?? 1);
      }
    }
  }

  final units = <int>{};
  final zones = <(Side, String), int>{};
}

/// A surface can decline a cue, prepare it in the next layout, or already
/// have its exact geometry and tiles. False returns to the Flutter ticker.
typedef PlaybackPass = ({Future<bool> shown, bool prepared});

abstract interface class BattlePlayback {
  PlaybackPass? play(BattleCue cue, Duration duration);
  void stop();
}

/// Serializes presentation only. The legal state has already advanced on the
/// controller. Skipping completes the same transaction without replaying it.
final class AnimationDirector extends ChangeNotifier {
  AnimationDirector(TickerProvider vsync)
    : _clock = AnimationController(
        vsync: vsync,
        animationBehavior: AnimationBehavior.preserve,
      ),
      _pulseClock = AnimationController(vsync: vsync) {
    _clock.addListener(() {
      final batch = _draw;
      if (batch != null &&
          batch.mine &&
          !batch.overflow &&
          _landing == null &&
          _clock.value >= DrawBatch.landingStart) {
        _landing = batch;
        _handChanges.value++;
      }
    });
    _pulseClock.addStatusListener((status) {
      if (status == AnimationStatus.completed) _clearConversions();
    });
  }

  final AnimationController _clock, _pulseClock;
  BattlePlayback? playback;
  BattlePlayback? _running;
  bool _next = false;
  ConversionPulse? _conversions;
  ConversionPulse? get conversions => _conversions;
  Animation<double> get conversionClock => _pulseClock.view;

  void _clearConversions() {
    if (_conversions == null) return;
    _pulseClock.stop();
    _conversions = null;
    notifyListeners();
  }

  BattleCue? _cue;
  DrawBatch? _draw;
  DrawBatch? get draw => _draw;
  final _draws = <PlayerView, _DrawQueue>{};
  final _handChanges = ValueNotifier(0);
  Listenable get handChanges => _handChanges;
  DrawBatch? _landing;
  DrawBatch? get landing => _landing;

  /// Reserve the new slots when the action arrives, even if its effects
  /// will play only after an earlier action has finished.
  void reserveDraws(PlayerView from, PlayerView next, List<GameEvent> events) {
    if (from.side != next.side ||
        _draws.containsKey(next) ||
        !events.any(
          (e) => e.type == EventType.draw || e.type == EventType.overdraw,
        )) {
      return;
    }
    final queue = _DrawQueue(from, next, presentation(events));
    _draws[next] = queue;
    if (queue.hasPending) _handChanges.value++;
  }

  bool awaitingDraw(PlayerView view, int handIndex) =>
      _draws.values.any((queue) => queue.holds(view, handIndex));

  int opponentHandCount(PlayerView view) {
    final p = view.opponent;
    var count = p.handCount;
    for (final queue in _draws.values) {
      if (queue.appliesTo(view)) count -= queue.opposing;
    }
    return count.clamp(p.revealed.length, p.handCount);
  }

  List<int> fanOrder(PlayerView view, {DrawBatch? entering}) => _draws.isEmpty
      ? view.handOrder
      : [
          for (final index in view.handOrder)
            if (!awaitingDraw(view, index) ||
                entering?.includes(view, index) == true)
              index,
        ];

  BattleCue? _impact;
  BattleCue? get upcomingImpact => _impact;
  bool _locked = false, _skip = false, _disposed = false;
  List<Piece>? _from, _to;

  BattleCue? get cue => _cue;
  GameEvent? get event => _cue?.event;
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
      case EventType.convert:
        if (actor == null) return pieces;
        final converted =
            e.exposed ??
            Piece.hidden(actor.uid, actor.owner, actor.slot, lane: actor.lane);
        return [for (final p in pieces) p.uid == actor.uid ? converted : p];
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
        return unit == null
            ? pieces
            : insertInLine(
                pieces,
                e.code == 'front' ? unit.copyWith(lane: Lane.front) : unit,
              );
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
      case EventType.promote:
        return [
          for (final p in pieces)
            p.uid != e.target || p.masked
                ? p
                : p.copyWith(
                    attack: (e.value ?? p.attack) - p.linkedAttack,
                    health: e.defense,
                    maxHealth: e.defense,
                    traits: {...p.traits, Trait.veteran},
                  ),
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

  // Only the painter needs this boundary. A counter can add defense and
  // still allow the order to resolve. Never show or announce a second card.
  static List<GameEvent> presentation(List<GameEvent> events) {
    final index = events.indexWhere(
      (e) => e.type == EventType.order && e.responseEvents > 0,
    );
    if (index < 0) return events;
    final e = events[index];
    final resume = index + 1 + e.responseEvents;
    if (resume > events.length) return events;
    return [
      ...events.take(resume),
      GameEvent(
        EventType.order,
        side: e.side,
        cardId: e.cardId,
        target: e.target,
        code: 'resume',
      ),
      ...events.skip(resume),
    ];
  }

  Future<void> play(
    List<GameEvent> events,
    PlayerView? next, {
    PlayerView? from,
    RuleBook? rules,
    bool instant = false,
    bool live = false,
    bool quick = false,
    bool reduce = false,
    void Function(GameEvent)? onCue,
    void Function(BattleCue)? onEffect,
  }) async {
    if (_locked || _disposed) {
      throw StateError('Animation director unavailable');
    }
    _clearConversions();
    _locked = true;
    _skip = false;
    _to = from?.pieces;
    _from = _to;
    try {
      // A live board already shows the final state. In a replay or during
      // the opponent's turn, follow the staged board to its first conversion.
      // Neither path adds a delay to the event queue or to the next action.
      final changes = events.where((e) => e.type == EventType.convert).toList();
      var pulsed = instant || reduce || changes.isEmpty;
      void pulse() {
        pulsed = true;
        _conversions = ConversionPulse(changes);
        _pulseClock.duration = Duration(milliseconds: quick ? 240 : 460);
        _pulseClock.forward(from: 0);
        final played = <BattleSound?>{};
        for (final e in changes) {
          final effect = BattleCue.visible(
            e,
            _to ?? const [],
            rules,
            from?.side ?? next?.side,
          );
          if (played.add(effect.sound)) onEffect?.call(effect);
        }
      }

      if (live && !pulsed) pulse();
      BattleCue? best;
      if (!instant && !reduce && from != null && next != null) {
        reserveDraws(from, next, events);
      }
      final draws = instant || reduce ? null : _draws[next];
      final frames = instant || reduce
          ? events
          : draws?.events ?? presentation(events);
      var batchEnd = -1;
      for (final (index, e) in frames.indexed) {
        if (_skip || _disposed) break;
        if (e.privateCounter) continue;
        if (index < batchEnd) {
          onCue?.call(e);
          continue;
        }
        _draw = draws?.at(index);
        if (_draw case final batch?) batchEnd = index + batch.cards.length;
        final previous = _cue;
        final start = _from = _to;
        final cue = _cue = BattleCue.visible(
          e,
          start ?? const [],
          rules,
          from?.side ?? next?.side,
          following: instant || reduce ? const [] : frames.skip(index + 1),
        );
        final resumed = e.type == EventType.order && e.code == 'resume';
        if (!resumed) onCue?.call(e);
        if (start != null && (!instant || onEffect != null)) {
          _to = _stage(start, e, next, rules);
        }
        final reveal = from != null && showCardEvent(e);
        if (instant || reduce) {
          if (cue.priority > (best?.priority ?? 0)) best = cue;
          // Reduced motion keeps a static, readable card.
          if (instant || !reveal) continue;
        }
        if (e.type == EventType.convert) {
          if (!pulsed) pulse();
          continue;
        }
        // Multi-target status changes show every value but sound like one
        // action. Never coalesce damage, counterfire or separate actions.
        final grouped = switch (e.type) {
          EventType.heal ||
          EventType.buff ||
          EventType.salvage ||
          EventType.draw ||
          EventType.link ||
          EventType.immunity ||
          EventType.suppress =>
            previous?.event.type == e.type && previous?.sound == cue.sound,
          _ => false,
        };
        final covered =
            live &&
            changes.isNotEmpty &&
            (e.type == EventType.order || e.type == EventType.deploy);
        if (!reduce && !grouped && !covered && !resumed) onEffect?.call(cue);
        final duration =
            _draw?.durationMs ??
            (!reveal
                ? cue.durationMs
                : e.type == EventType.reveal
                ? 1900
                : 1750);
        if (duration == 0) continue;
        _clock.duration = Duration(milliseconds: duration ~/ (quick ? 2 : 1));
        _clock.value = 0;
        _next = false;
        final surface = _running =
            reduce || _conversions != null || _draw != null ? null : playback;
        // Firing does not move units in the rules engine. A direct hit on
        // that same target can share the firing layout and texture upload.
        // Both events keep their own sound, timing and interruption points.
        _impact = null;
        if (surface != null &&
            (e.type == EventType.attack || e.type == EventType.retaliate) &&
            index + 1 < frames.length) {
          final hit = frames[index + 1];
          if (hit.type == EventType.damage &&
              hit.target == e.target &&
              (hit.value ?? 0) > 0) {
            _impact = BattleCue.visible(
              hit,
              start ?? const [],
              rules,
              from?.side ?? next?.side,
            );
          }
        }
        final pass = surface?.play(cue, _clock.duration!);
        if (pass?.prepared != true) notifyListeners();
        if (pass != null) {
          final shown = await pass.shown;
          _running = null;
          if (shown || _skip || _disposed || _next) continue;
          // A missing canvas, failed capture or inactive route uses the same
          // Flutter presentation path as a native client.
          notifyListeners();
        }
        _running = null;
        if (!_skip && !_next && !_disposed) await _clock.forward().orCancel;
        if (_draw case final batch?) {
          draws!.land(batch);
          _draw = null;
          _landing = null;
          if (!_disposed) {
            if (!batch.overflow) _handChanges.value++;
            notifyListeners();
          }
        }
      }
      if (!_skip && !_disposed && best != null) onEffect?.call(best);
    } on TickerCanceled {
      // Explicit skip or route disposal.
    } finally {
      _draw = null;
      _landing = null;
      final remaining = _draws.remove(next);
      if (!_disposed && remaining?.hasPending == true) {
        _handChanges.value++;
      }
      _cue = _impact = null;
      _from = _to = null;
      _locked = false;
      if (!_disposed) notifyListeners();
    }
  }

  void next() {
    _next = true;
    _running?.stop();
    if (_clock.isAnimating) _clock.stop(canceled: false);
  }

  void skip() {
    _skip = true;
    if (_draws.isNotEmpty) {
      _draws.clear();
      _landing = null;
      _handChanges.value++;
    }
    _running?.stop();
    _clock.stop();
    _clearConversions();
  }

  @override
  void dispose() {
    _disposed = true;
    _running?.stop();
    _clock.dispose();
    _draws.clear();
    _handChanges.dispose();
    _pulseClock.dispose();
    super.dispose();
  }
}
