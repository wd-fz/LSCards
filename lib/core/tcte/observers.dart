part of '../engine/engine.dart';

extension _Observers on _Resolution {
  // Usage belongs to the commander, even when a copy leaves the board.
  // A shared name intentionally spans different cards within this seat.
  bool useAbility(Ability a, CardDef card, _Context ctx) {
    if (a.limit == RepeatLimit.none) return true;
    final index = card.abilities.indexOf(a);
    final group = switch (a.limit) {
      RepeatLimit.perUnit => 'unit:${ctx.self?.uid}:$index',
      RepeatLimit.perCard => 'card:${RuleBook.printId(card.id)}:$index',
      RepeatLimit.shared => 'skill:${a.skill}',
      RepeatLimit.none => throw StateError('Unlimited rule'),
    };
    final key = 'uses:$group';
    if (s.player(ctx.side).count(key) >= a.uses) return false;
    increment(ctx.side, key, 1);
    return true;
  }

  void clearLimits() {
    if (!rules.limits) return;
    for (final side in Side.values) {
      final p = s.player(side);
      if (p.campaign.keys.any((k) => k.startsWith('uses:'))) {
        player(
          side,
          p.copyWith(
            campaign: {...p.campaign}
              ..removeWhere((k, _) => k.startsWith('uses:')),
          ),
        );
      }
    }
  }

  /// The original formation is the audience. A unit recruited by an observer
  /// must not hear the same event that brought it into play.
  void announce(
    Trigger? ally,
    Trigger? enemy,
    Side side,
    int depth, {
    Piece? source,
    CardDef? card,
    int value = 0,
    Iterable<Piece>? audience,
    bool excludeSource = true,
  }) {
    final events = rules.customEvents;
    if (finished || (!events.contains(ally) && !events.contains(enemy))) return;
    final original = audience ?? s.pieces;
    scheduled(
      ally,
      side,
      depth + 1,
      source: source,
      played: card,
      value: value,
    );
    scheduled(
      enemy,
      side.other,
      depth + 1,
      source: source,
      played: card,
      value: value,
    );
    for (final old in original) {
      if (finished) return;
      final trigger = old.owner == side ? ally : enemy;
      if (trigger == null ||
          (excludeSource && old.uid == source?.uid) ||
          !rules.listens(rules[old.cardId], trigger, old.keywordLevels)) {
        continue;
      }
      final live = s.piece(old.uid);
      if (live == null ||
          live.owner != old.owner ||
          live.cardId != old.cardId ||
          live.suppressed) {
        continue;
      }
      fire(
        live,
        trigger,
        source: source,
        played: card,
        value: value,
        depth: depth + 1,
      );
    }
  }

  void reaction(
    Trigger trigger,
    Side defending,
    int depth, {
    Piece? source,
    CardDef? card,
    int value = 0,
  }) {
    if (finished ||
        defending == s.active ||
        !rules.customEvents.contains(trigger) ||
        s.player(defending).secrets.isEmpty) {
      return;
    }
    interrupt(
      trigger,
      source: source,
      card: card ?? rules[source?.cardId ?? hq(defending.other).cardId],
      value: value,
      depth: depth + 1,
    );
  }

  void woundedHq(
    Side side,
    Piece? source,
    CardDef? card,
    int value,
    int depth,
    Iterable<Piece> audience,
  ) {
    reaction(
      Trigger.hqHurt,
      side,
      depth,
      source: source,
      card: card,
      value: value,
    );
    announce(
      Trigger.hqHurt,
      Trigger.enemyHqHurt,
      side,
      depth,
      source: source,
      card: card,
      value: value,
      audience: audience,
      excludeSource: false,
    );
  }
}
