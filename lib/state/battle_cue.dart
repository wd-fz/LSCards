import '../core/core.dart';

/// Only these named samples can be loaded. Original seven-cue packs can still
/// supply the generic hit, movement and reveal sounds.
enum BattleSound {
  attack,
  deploy,
  death,
  advance,
  reveal,
  turn,
  victory,
  rifle,
  cannon,
  howitzer,
  strafe,
  dive,
  tracks,
  impact,
  breach,
  ricochet,
  wreck,
  dispatch,
  stamp,
  lock,
  shatter('break'),
  withdraw,
  defeat,
  repair,
  shield,
  rally,
  link,
  capture,
  card,
  convert,
  shuffle;

  const BattleSound([this._file]);
  final String? _file;
  String get file => _file ?? name;
  BattleSound? get fallback => switch (this) {
    rifle || cannon || howitzer || strafe || dive => attack,
    tracks || withdraw => advance,
    stamp || convert => deploy,
    wreck => death,
    dispatch || shuffle => reveal,
    _ => null,
  };
}

/// Presentation only. Use pieces at this event boundary, never the resulting
/// board: a unit may still be concealed, or have died by the end of the action.
final class BattleCue {
  const BattleCue(
    this.event, {
    this.kind,
    this.card,
    this.affected = const {},
    this.interrupted = false,
    this.headquarters = false,
    this.viewer,
    this.pan = 0,
  });

  factory BattleCue.visible(
    GameEvent e,
    List<Piece> pieces,
    RuleBook? rules,
    Side? viewer, {
    Iterable<GameEvent> following = const [],
  }) {
    final source = pieces.where((p) => p.uid == e.source).firstOrNull;
    final target = pieces.where((p) => p.uid == e.target).firstOrNull;
    CardKind? visibleKind(Piece? p) =>
        p == null || p.masked ? null : rules?.resolve(p.cardId)?.kind;
    final focus = switch (e.type) {
      EventType.promote ||
      EventType.victory ||
      EventType.damage ||
      EventType.heal ||
      EventType.buff ||
      EventType.pin ||
      EventType.suppress ||
      EventType.immunity ||
      EventType.recall => target,
      _ => source,
    };
    var pan = 0.0;
    if (focus != null) {
      final count = pieces
          .where(
            (p) =>
                p.lane == focus.lane &&
                (p.lane == Lane.front || p.owner == focus.owner),
          )
          .length;
      pan = ((focus.slot - (count - 1) / 2) * .13).clamp(-.38, .38);
    }
    // Only public identities at this boundary can select a visual. In
    // particular the source of a reveal is the attacker, not the counter.
    final id = switch (e.type) {
      EventType.victory
          when e.source == null ||
              source == null ||
              !source.masked && !source.has(Trait.covert) =>
        e.cardId,
      EventType.order || EventType.reveal || EventType.deploy => e.cardId,
      EventType.attack ||
      EventType.retaliate ||
      EventType.advance ||
      EventType.death => source?.masked == false ? source?.cardId : null,
      _ => null,
    };
    final card = id == null ? null : rules?.resolve(id);
    final affected = <int>{};
    var interrupted = false;
    if (card != null &&
        (e.type == EventType.order ||
            e.type == EventType.reveal ||
            e.type == EventType.deploy ||
            e.type == EventType.death &&
                card.abilities.any((a) => a.trigger == Trigger.death) ||
            e.type == EventType.advance)) {
      // Until the next actor takes over, use actual public changes. This
      // includes random hits, stat changes and removals, never hidden piles.
      for (final next in following) {
        if (next.type == EventType.reveal) {
          interrupted = e.type == EventType.order && affected.isEmpty;
          break;
        }
        if (const {
          EventType.order,
          EventType.attack,
          EventType.retaliate,
          EventType.deploy,
          EventType.turn,
          EventType.advance,
          EventType.cancel,
          EventType.fatigue,
          EventType.victory,
        }.contains(next.type)) {
          break;
        }
        final uid = switch (next.type) {
          EventType.death => next.source,
          EventType.retreat || EventType.control => next.source,
          EventType.convert when next.code == 'unit' => next.source,
          EventType.damage ||
          EventType.buff ||
          EventType.heal ||
          EventType.promote ||
          EventType.trait ||
          EventType.recall ||
          EventType.suppress ||
          EventType.pin ||
          EventType.immunity ||
          EventType.link => next.target,
          _ => null,
        };
        if (uid != null && pieces.any((p) => p.uid == uid && !p.masked)) {
          affected.add(uid);
        }
      }
    }
    return BattleCue(
      e,
      card: card,
      affected: affected,
      interrupted: interrupted,
      kind: e.type == EventType.victory ? card?.kind : visibleKind(source),
      headquarters:
          visibleKind(target) == CardKind.headquarters &&
          (e.type != EventType.victory ||
              target!.health <= 0 && target.owner != e.side),
      viewer: viewer,
      pan: pan,
    );
  }

  final GameEvent event;
  final CardKind? kind;
  final CardDef? card;
  final Set<int> affected;
  final bool interrupted;
  final bool headquarters;
  final Side? viewer;
  final double pan;

  bool get blocked => event.type == EventType.damage && event.value == 0;
  bool get finale => event.type == EventType.victory && headquarters;
  static const collapseAt = .36;
  bool get returning => event.type == EventType.retaliate;
  bool get negative => (event.value ?? 0) < 0 || (event.defense ?? 0) < 0;
  bool get air => kind == CardKind.fighter || kind == CardKind.bomber;

  BattleSound? get sound => switch (event.type) {
    EventType.attack || EventType.retaliate => switch (kind) {
      CardKind.infantry => BattleSound.rifle,
      CardKind.tank => BattleSound.cannon,
      CardKind.artillery => BattleSound.howitzer,
      CardKind.fighter => BattleSound.strafe,
      CardKind.bomber => BattleSound.dive,
      _ => BattleSound.attack,
    },
    EventType.damage when blocked => BattleSound.ricochet,
    EventType.damage when headquarters => BattleSound.breach,
    EventType.damage => BattleSound.impact,
    EventType.deploy => BattleSound.deploy,
    EventType.death => BattleSound.wreck,
    EventType.advance when kind == CardKind.tank => BattleSound.tracks,
    EventType.advance => BattleSound.advance,
    EventType.recall || EventType.retreat => BattleSound.withdraw,
    EventType.capture when event.side != null => BattleSound.capture,
    EventType.pin when event.value != 0 => BattleSound.lock,
    EventType.immunity when event.value != 0 => BattleSound.shield,
    EventType.suppress ||
    EventType.cancel ||
    EventType.immunity => BattleSound.shatter,
    EventType.capacity when negative => BattleSound.shatter,
    EventType.heal => BattleSound.repair,
    EventType.link => negative ? BattleSound.withdraw : BattleSound.link,
    EventType.buff => negative ? BattleSound.withdraw : BattleSound.rally,
    EventType.convert =>
      event.code == 'unit' ? BattleSound.convert : BattleSound.shuffle,
    EventType.promote ||
    EventType.control ||
    EventType.morale => BattleSound.rally,
    EventType.order => BattleSound.stamp,
    EventType.intel || EventType.reveal => BattleSound.dispatch,
    EventType.unmask => BattleSound.reveal,
    EventType.salvage ||
    EventType.draw ||
    EventType.overdraw => BattleSound.card,
    EventType.turn => BattleSound.turn,
    EventType.victory =>
      viewer != null && event.side != null && event.side != viewer
          ? BattleSound.defeat
          : BattleSound.victory,
    _ => null,
  };

  // Reduced motion and fast mode play a single meaningful cue per action.
  int get priority => switch (event.type) {
    EventType.victory => 10,
    EventType.attack => 9,
    EventType.death || EventType.cancel || EventType.convert => 8,
    EventType.reveal || EventType.damage => 7,
    EventType.deploy || EventType.order || EventType.advance => 6,
    EventType.turn => 5,
    EventType.draw => 1,
    _ => sound == null ? 0 : 3,
  };

  double get gain => switch (event.type) {
    EventType.salvage || EventType.draw || EventType.overdraw => .29,
    EventType.retaliate => .41,
    EventType.damage when blocked => .44,
    EventType.damage => .48,
    EventType.attack when air => .46,
    EventType.attack => .57,
    EventType.death => .54,
    EventType.convert => .52,
    EventType.victory || EventType.deploy || EventType.turn => .55,
    _ => .44,
  };

  int get durationMs {
    if (finale) return 1800;
    if (event.type == EventType.attack || returning) {
      final ms = switch (kind) {
        CardKind.infantry => 340,
        CardKind.tank => 365,
        CardKind.artillery => 455,
        CardKind.fighter => 470,
        CardKind.bomber => 550,
        _ => 245,
      };
      return returning ? (ms * .655).round() : ms;
    }
    return switch (event.type) {
      EventType.deploy when card?.maneuver == Maneuver.sabreChoice => 475,
      EventType.deploy when affected.length > 1 => 510,
      EventType.deploy => 320,
      EventType.trait when (event.value ?? 0) > 0 => 220,
      EventType.control => 365,
      EventType.unmask => 260,
      EventType.morale || EventType.intel => 575,
      EventType.advance || EventType.retreat => 310,
      EventType.damage when headquarters => 370,
      EventType.damage || EventType.heal => 310,
      EventType.death => 425,
      EventType.reveal || EventType.order => 480,
      EventType.capture => 325,
      EventType.recall || EventType.cancel => 255,
      EventType.turn => 145,
      EventType.buff
          when event.code == 'mountain' || event.code == 'mobilize' =>
        470,
      EventType.link || EventType.immunity => 370,
      EventType.promote ||
      EventType.buff ||
      EventType.suppress ||
      EventType.pin => 280,
      EventType.capacity => 360,
      EventType.credits when (event.value ?? 0) > 0 => 360,
      _ => 0,
    };
  }
}
