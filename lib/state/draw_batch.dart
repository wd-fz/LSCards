part of 'animation_director.dart';

typedef Arrival = ({String? face, int? index});

/// Transient, viewer-local animation data. Neither events nor replays carry
/// a card identity for a private draw.
final class DrawBatch {
  const DrawBatch(this.owner, this.viewer, this.cards, this.overflow);
  static const landingStart = .65;
  final Side owner, viewer;
  final List<Arrival> cards;
  final bool overflow;
  bool get mine => owner == viewer;
  bool includes(int index) => cards.any((c) => c.index == index);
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
    if (indices.isEmpty || before.phase == Phase.mulligan) return;
    // Only use an unambiguous appended suffix of this viewer's hand. A
    // conversion, discard or recall can invalidate that correspondence.
    final start = view.hand.length - indices.length;
    if (start < 0 || start > before.hand.length) return;
    final played = events.any(
      (e) =>
          e.side == view.side &&
          (e.type == EventType.order && e.code != 'resume' ||
              e.type == EventType.deploy),
    );
    if (start < before.hand.length - (played ? 1 : 0)) return;
    var previous = 0;
    for (final card in view.hand.take(start)) {
      while (previous < before.hand.length &&
          RuleBook.printId(before.hand[previous]) != RuleBook.printId(card)) {
        previous++;
      }
      if (previous++ >= before.hand.length) return;
    }
    for (final (i, eventIndex) in indices.indexed) {
      _places[eventIndex] = start + i;
      pending.add(start + i);
    }
  }

  final PlayerView view;
  final List<GameEvent> events;
  final _places = <int, int>{};
  final pending = <int>{};
  late int opposing;
  bool get hasPending => opposing > 0 || pending.isNotEmpty;

  bool appliesTo(PlayerView current) =>
      view.side == current.side && view.revision <= current.revision;

  // The board can already be showing a later commit while this draw waits
  // its turn. Only carry the hold forward for the same private hand slot.
  bool holds(PlayerView current, int index) =>
      pending.contains(index) &&
      (identical(current, view) ||
          (appliesTo(current) &&
              index < current.hand.length &&
              RuleBook.printId(current.hand[index]) ==
                  RuleBook.printId(view.hand[index])));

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
      cards.add((face: id, index: slot));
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
