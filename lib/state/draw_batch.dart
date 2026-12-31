part of 'animation_director.dart';

final class Arrival {
  const Arrival._(this.face, this.index, this._origin);
  final String? face;
  final int? index;
  final GameEvent? _origin;

  // A later action can discard another card, or even this very copy,
  // before the queued flight has reached the hand.
  int? positionIn(PlayerView? current) => _origin == null || current == null
      ? index
      : current.drawOrigins?[_origin];
}

/// Transient, viewer-local animation data. Neither events nor replays carry
/// a card identity for a private draw.
final class DrawBatch {
  const DrawBatch(this.owner, this.viewer, this.cards, this.overflow);
  static const landingStart = .65;
  final Side owner, viewer;
  final List<Arrival> cards;
  final bool overflow;
  bool get mine => owner == viewer;
  bool includes(PlayerView view, int index) =>
      cards.any((c) => c.positionIn(view) == index);
  int get durationMs => (mine ? 1050 : 540) + (cards.length - 1) * 135;
}

final class _DrawQueue {
  _DrawQueue(PlayerView before, this.view, this.events) {
    // Only the number of incoming card backs is public.
    opposing = events
        .where((e) => e.type == EventType.draw && e.side == view.side.other)
        .length;
    final indices = [
      for (final (i, e) in events.indexed)
        if (e.type == EventType.draw && e.side == view.side) i,
    ];
    if (indices.isEmpty) return;
    if (view.drawOrigins case final origins?) {
      for (final i in indices) {
        if (origins[events[i]] case final slot?) {
          _places[i] = slot;
          pending.add(slot);
          _origins[slot] = events[i];
        }
      }
      return;
    }
    // Standalone previews can supply snapshots without live event identities.
    // Only use an unambiguous appended suffix of this viewer's hand. A
    // conversion, discard or recall can invalidate that correspondence.
    if (before.phase == Phase.mulligan) return;
    final start = view.hand.length - indices.length;
    final prior = [...before.hand, ...before.secrets];
    if (start < 0 || start > prior.length) return;
    final played = events.any(
      (e) =>
          e.side == view.side &&
          (e.type == EventType.order && e.code != 'resume' ||
              e.type == EventType.deploy),
    );
    if (start < before.hand.length - (played ? 1 : 0)) return;
    var previous = 0;
    for (final card in view.hand.take(start)) {
      while (previous < prior.length &&
          RuleBook.printId(prior[previous]) != RuleBook.printId(card)) {
        previous++;
      }
      if (previous++ >= prior.length) return;
    }
    for (final (i, eventIndex) in indices.indexed) {
      _places[eventIndex] = start + i;
      pending.add(start + i);
    }
  }

  final PlayerView view;
  final List<GameEvent> events;
  final _places = <int, int>{};
  final _origins = <int, GameEvent>{};
  final pending = <int>{};
  late int opposing;
  bool get hasPending => opposing > 0 || pending.isNotEmpty;

  bool appliesTo(PlayerView current) =>
      view.side == current.side && view.revision <= current.revision;

  // The board can already be showing a later commit while this draw waits
  // its turn. Only carry the hold forward for the same private hand slot.
  bool holds(PlayerView current, int index) {
    if (identical(current, view)) return pending.contains(index);
    if (!appliesTo(current) || index >= current.hand.length) return false;
    if (_origins.isNotEmpty) {
      return pending.any((i) => current.drawOrigins?[_origins[i]!] == index);
    }
    return pending.contains(index) &&
        RuleBook.printId(current.hand[index]) ==
            RuleBook.printId(view.hand[index]);
  }

  DrawBatch? at(int index) {
    final e = events[index];
    if (e.type != EventType.draw && e.type != EventType.overdraw) return null;
    final side = e.side;
    if (side == null) return null;
    final overflow = e.type == EventType.overdraw;
    final cards = <Arrival>[];
    for (var i = index; i < events.length && cards.length < 3; i++) {
      final next = events[i];
      if (next.side != side || next.type != e.type) break;
      final slot = _places[i];
      final id = side != view.side
          ? null
          : overflow
          ? next.cardId
          : slot == null
          ? null
          : view.hand[slot];
      cards.add(Arrival._(id, slot, _origins[slot]));
    }
    return DrawBatch(side, view.side, cards, overflow);
  }

  void land(DrawBatch batch) {
    if (batch.overflow) return;
    if (!batch.mine) {
      opposing -= batch.cards.length;
      return;
    }
    for (final card in batch.cards) {
      pending.remove(card.index);
    }
  }
}
