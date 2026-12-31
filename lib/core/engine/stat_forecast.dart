part of 'forecast.dart';

/// Signed changes relative to the face that the player is looking at.
typedef ProjectedStats = ({int attack, int defense, bool uncertain});
typedef ProjectedDraw = ({
  int cards,
  int overflow,
  int fatigue,
  bool uncertain,
});

/// Aiming is a read-only projection. A draw never carries an identity here.
final class ActionPreview {
  const ActionPreview({
    this.hits = const {},
    this.stats = const {},
    this.draws = const {},
  });
  final Map<int, ProjectedHit> hits;
  final Map<int, ProjectedStats> stats;
  final Map<Side, ProjectedDraw> draws;
  Set<int> get affected => {...hits.keys, ...stats.keys};
}

extension _StatForecast on _Forecast {
  ActionPreview statsAndDraws() {
    final stats = <int, ProjectedStats>{};
    for (final p in view.pieces) {
      final projected = field[p.uid];
      if (projected == null) continue;
      // Links break on death and suppression. A hidden partner's status
      // is not part of the preview and cannot be inferred here.
      final broken = projected.links.entries.fold<int>(0, (lost, link) {
        final partner = field[link.key];
        return partner != null && (partner.health == 0 || partner.suppressed)
            ? lost + link.value
            : lost;
      });
      final attack = !unit(p) || projected.health == 0
          ? 0
          : projected.attack - broken - p.attack;
      final uncertain = _maybeBuff.contains(p.uid);
      // Do not print a definite new HQ value beside an uncertain hit.
      final defense = uncertain && !unit(p) ? 0 : projected.health - p.health;
      if (attack != 0 || defense != 0 || uncertain) {
        stats[p.uid] = (attack: attack, defense: defense, uncertain: uncertain);
      }
    }
    return ActionPreview(hits: estimates, stats: stats, draws: draws);
  }

  void boost(Piece original, int attack, int defense) {
    final p = field[original.uid];
    if (p == null || p.health <= 0) return;
    final changed = p.boost(unit(p) ? attack : 0, defense);
    if (defense < 0) hit(p, -defense, fixed: true, damage: false);
    field[p.uid] = changed;
  }

  void draw(Side owner, int? count, {int reserved = 0}) {
    final commander = owner == side ? view.me : view.opponent;
    if (commander.drawPaused || count != null && count <= 0) return;
    final prior = draws[owner];
    final requested = count ?? 0;
    final received = prior?.cards ?? 0;
    final used = received + (prior?.overflow ?? 0);
    final available = min(requested, max(0, commander.deckCount - used));
    // A card leaves our hand before its deploy ability resolves. Reserved
    // cards still occupy space, regardless of what the opponent can see.
    final room =
        handLimit -
        commander.handCount -
        received -
        reserved +
        (playingCard && owner == side ? 1 : 0);
    final incoming = min(available, max(0, room));
    var fatigue = prior?.fatigue ?? 0;
    for (
      var i = available;
      i < min(requested, available + 99) && !finished;
      i++
    ) {
      fatigue++;
      hit(headquarters(owner), commander.fatigue + fatigue);
    }
    draws[owner] = (
      cards: received + incoming,
      overflow: used - received + available - incoming,
      fatigue: fatigue,
      uncertain: count == null || prior?.uncertain == true,
    );
  }

  // Public reactions only. A shielded hit, a stat reduction and a lethal
  // hit must never trigger an ability that requires surviving damage.
  void react(Piece source, Trigger trigger, {bool possible = false}) {
    final definition = rules[source.cardId];
    if (trigger == Trigger.death && definition.maneuver == Maneuver.pat) {
      draw(source.owner, possible ? null : 1);
    }
    for (final a in definition.abilities) {
      if (a.trigger != trigger || a.bound) continue;
      for (final e in a.effects) {
        if (e.type != EffectType.draw &&
            e.type != EffectType.heal &&
            e.type != EffectType.buff) {
          continue;
        }
        final s = e.selector;
        final uncertain = possible || !fixedStatReaction(a, e);
        final other = source.owner.other;
        if (e.type == EffectType.draw) {
          if (s.target == Target.self ||
              s.target == Target.ownHq ||
              s.target == Target.enemyHq) {
            draw(
              s.target == Target.enemyHq ? other : source.owner,
              uncertain ? null : e.amount,
            );
          }
          continue;
        }
        for (final p in field.values.toList()) {
          if (p.health <= 0 ||
              !legal.matches(s, source.owner, p, self: source)) {
            continue;
          }
          final affected = switch (s.target) {
            Target.self => p.uid == source.uid,
            Target.ownHq => !unit(p) && p.owner == source.owner,
            Target.enemyHq => !unit(p) && p.owner == other,
            Target.allAllies =>
              p.owner == source.owner && (unit(p) || s.includeHq),
            Target.allEnemies => p.owner == other && (unit(p) || s.includeHq),
            _ => false,
          };
          if (!affected) continue;
          if (uncertain) {
            _maybeBuff.add(p.uid);
          } else if (e.type == EffectType.heal) {
            field[p.uid] = p.gainDefense(e.amount);
          } else {
            boost(p, e.amount, e.defense);
          }
        }
      }
    }
  }
}
