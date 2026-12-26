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
        if (old.origin != p.origin || old.cardId != p.cardId) fail('identity');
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
      for (final side in Side.values) {
        final real = state.player(side);
        final public = side == seat ? view.me : view.opponent;
        if (real.hand.length != public.handCount ||
            real.revealed.length != public.revealed.length) {
          fail('hand length');
        }
        for (final i in real.revealed) {
          known++;
          if (i < 0 ||
              i >= real.hand.length ||
              public.revealed[i] != real.hand[i]) {
            fail('intel index');
          }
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
