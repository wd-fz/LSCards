import 'package:lscards/core/core.dart';

/// Independent checks on zone visibility and board topology after each action.
/// This runs only in the simulator, never as part of a player's legal choices.
final class FieldAudit {
  FieldAudit(this.engine);
  final GameEngine engine;
  int projections = 0, masked = 0, known = 0;
  final counts = <EventType, int>{};
  final played = <String, int>{};

  void check(MatchState before, GameAction action, Transition next) {
    final state = next.state;
    Never fail(String label) => throw StateError(
      '$label at turn ${state.turn} #${state.revision}, ${action.toJson()}',
    );
    if (action case Play(:final index)) {
      final id = before.player(before.active).hand[index];
      played[id] = (played[id] ?? 0) + 1;
    }
    final actor = before.active;
    final changedReserve =
        action is Disarm ||
        state.player(actor).secrets.length >
            before.player(actor).secrets.length;
    if (changedReserve) {
      if (next.events.isNotEmpty) fail('public event on private counter');
      final previous = engine.view(before, actor);
      final current = engine.view(state, actor);
      final row = previous.handOrder.map(previous.handCard).toList();
      if (current.handOrder.length != row.length ||
          current.handOrder.indexed.any(
            (e) => current.handCard(e.$2) != row[e.$1],
          )) {
        fail('counter changed hand positions');
      }
    }
    for (final e in next.events) {
      counts[e.type] = (counts[e.type] ?? 0) + 1;
      if (e.type == EventType.deploy &&
          e.cardId != null &&
          engine.rules[e.cardId!].traits.contains(Trait.covert)) {
        fail('hidden deployment');
      }
      if (e.cardId != null &&
          const {
            EventType.draw,
            EventType.intel,
            EventType.secretSet,
          }.contains(e.type)) {
        fail('private card in public event');
      }
    }
    final ids = <int>{};
    final lines = <Set<int>>[{}, {}, {}];
    for (final p in state.pieces) {
      final row = p.lane == Lane.front ? 2 : p.owner.index;
      if (p.lane == Lane.front && p.owner != state.front) fail('split front');
      if (!ids.add(p.uid) || !lines[row].add(p.slot)) fail('duplicate piece');
      if (before.piece(p.uid) case final old?) {
        final changed =
            RuleBook.printId(old.cardId) != RuleBook.printId(p.cardId);
        if (old.origin != p.origin ||
            changed &&
                !next.events.any(
                  (e) =>
                      e.type == EventType.convert &&
                      e.source == p.uid &&
                      e.code == 'unit' &&
                      e.cardId == (p.has(Trait.covert) ? null : p.cardId),
                )) {
          fail('identity');
        }
      }
      for (final uid in p.links.keys) {
        final partner = state.piece(uid);
        if (partner == null ||
            partner.owner != p.owner ||
            !partner.links.containsKey(p.uid)) {
          fail('broken link');
        }
      }
    }
    for (final line in lines) {
      if (line.length > laneSize ||
          line.any((i) => i < 0 || i >= line.length)) {
        fail('line gap');
      }
    }
    for (final seat in Side.values) {
      final view = engine.view(state, seat);
      projections++;
      for (final p in state.pieces) {
        final shown = view.piece(p.uid);
        final hidden = p.owner != seat && p.has(Trait.covert);
        if (shown == null ||
            shown.masked != hidden ||
            shown.slot != p.slot ||
            shown.owner != p.owner ||
            shown.lane != p.lane) {
          fail('projection');
        }
        if (hidden) {
          masked++;
          if (shown.attack != 0 ||
              shown.health != 0 ||
              shown.maxHealth != 0 ||
              shown.armor != 0 ||
              shown.traits.length != 1 ||
              !shown.has(Trait.covert) ||
              shown.links.isNotEmpty) {
            fail('leaked unit');
          }
        } else if (shown.cardId != p.cardId || shown.health != p.health) {
          fail('visible unit');
        }
      }
      if (view.opponent.secretCount != 0) fail('visible reserve');
      final own = state.player(seat);
      if (view.handOrder.length != own.handSize ||
          view.handOrder.toSet().length != own.handSize ||
          view.handOrder.any((i) => i < 0 || i >= own.handSize)) {
        fail('hand positions');
      }
      for (final side in Side.values) {
        final real = state.player(side);
        final public = side == seat ? view.me : view.opponent;
        if (real.handSize != public.handCount) fail('hand length');
        final cards = [...real.hand, ...real.secrets];
        final order = real.handOrder;
        for (final i in real.revealed) {
          if (i < 0 ||
              i >= real.hand.length ||
              public.revealed[order.indexOf(i)] != real.hand[i]) {
            fail('missing intel');
          }
        }
        // Previously identified counters remain publicly known in their
        // original position, including while excluded from new intel draws.
        for (final e in public.revealed.entries) {
          known++;
          if (e.key < 0 ||
              e.key >= order.length ||
              cards[order[e.key]] != e.value) {
            fail('intel index');
          }
        }
      }
      if (changedReserve && seat != actor) {
        final previous = engine.view(before, seat).opponent;
        final current = view.opponent;
        if (current.credits != previous.credits ||
            current.handCount != previous.handCount ||
            current.revealed.length != previous.revealed.length ||
            previous.revealed.entries.any(
              (e) => current.revealed[e.key] != e.value,
            )) {
          fail('counter revealed before trigger');
        }
      }
    }
  }

  @override
  String toString() => [
    'Checked $projections projections, $masked masked units, $known known cards, ${played.length} different cards played',
    for (final e in [
      EventType.intel,
      EventType.unmask,
      EventType.control,
      EventType.morale,
      EventType.suppress,
    ])
      '${e.name} ${counts[e] ?? 0}',
  ].join(', ');
}
