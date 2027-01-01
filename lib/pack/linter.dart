import '../core/core.dart';
import 'keyword_library.dart';

part 'program_lint.dart';

enum Severity { warning, error }

final class Diagnostic {
  const Diagnostic(this.id, this.code, this.severity, [this.path = '']);
  final String id, code, path;
  final Severity severity;
  bool get isError => severity == Severity.error;
  @override
  String toString() => '$id $path $code (${severity.name})';
}

final class CardLinter {
  const CardLinter();
  static bool validLabel(String value) =>
      value.isNotEmpty &&
      value.length <= 20 &&
      value.trim() == value &&
      !RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(value);
  static const cardLimit = 768;
  // Bound the in-memory catalog independently of the number of selected mods.
  // Allow the stock set and three full sets of card definitions and styles.
  static const catalogScale = 4;
  static const combinedCardLimit = cardLimit * catalogScale;

  static bool allowsTrigger(
    CardKind kind,
    Trigger trigger, {
    Lifetime lifetime = Lifetime.instant,
  }) {
    if (lifetime != Lifetime.instant) {
      if (kind != CardKind.order) return false;
      if (lifetime == Lifetime.granted) return trigger == Trigger.death;
      // Orders are played after the opening phase. Turn-bound effects expire
      // before the next refill and turn-start events can be delivered.
      return trigger.schedulable &&
          !(lifetime == Lifetime.turn &&
              (trigger == Trigger.refill || trigger == Trigger.turnStart));
    }
    return switch (kind) {
      CardKind.counter => trigger.counterEvent,
      CardKind.order => trigger == Trigger.deploy || trigger == Trigger.passive,
      _ =>
        !trigger.isReaction &&
            trigger != Trigger.beforeHqHurt &&
            trigger != Trigger.refill,
    };
  }

  static final identifier = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$');

  List<Diagnostic> check(RuleBook rules, {bool composed = false}) {
    final parts = composed ? 2 : 1;
    final issues = <Diagnostic>[];
    if (rules.mainFactions.isEmpty ||
        rules.factions.length > 32 * parts ||
        rules.cards.length > (composed ? combinedCardLimit : cardLimit)) {
      issues.add(const Diagnostic('pack', 'pack.size', Severity.error));
    }
    if (rules.definitions.length > KeywordLibrary.maxDefinitions * parts) {
      issues.add(const Diagnostic('pack', 'keyword.limit', Severity.error));
    } else {
      for (final k in rules.definitions.values) {
        final problem = rules.checkDefinition(k);
        if (problem != null) {
          issues.add(
            Diagnostic(k.id, 'keyword.invalid', Severity.error, problem),
          );
        }
        if (rules.checkScript(k.program) case final error?) {
          issues.add(_scriptError(k.id, k.source, error));
        }
      }
    }
    for (final faction in rules.factions.values) {
      final hq = rules.cards[faction.hq];
      if (!identifier.hasMatch(faction.id)) {
        issues.add(Diagnostic(faction.id, 'id.invalid', Severity.error));
      }
      if (faction.allyOnly) continue;
      if (hq == null ||
          hq.kind != CardKind.headquarters ||
          hq.faction != faction.id) {
        issues.add(Diagnostic(faction.id, 'hq.missing', Severity.error));
      }
    }
    for (final card in rules.cards.values) {
      issues.addAll(inspect(card, rules));
    }
    return issues;
  }

  static Diagnostic _scriptError(
    String id,
    String source,
    ScriptProblem error,
  ) {
    final p = error.position(source);
    return Diagnostic(
      id,
      'script.invalid',
      Severity.error,
      '${p.line}:${p.column}  ${error.message}',
    );
  }

  List<Diagnostic> inspect(CardDef card, RuleBook rules) {
    final issues = <Diagnostic>[];
    var path = '';
    void error(String code) =>
        issues.add(Diagnostic(card.id, code, Severity.error, path));
    void warn(String code) =>
        issues.add(Diagnostic(card.id, code, Severity.warning, path));
    if (!identifier.hasMatch(card.id)) error('id.invalid');
    if (!card.neutral && !rules.factions.containsKey(card.faction)) {
      error('faction.missing');
    }
    if (card.exile.isNotEmpty &&
        (!card.collectible ||
            card.rarity == Rarity.elite ||
            card.exile == card.faction ||
            !rules.factions.containsKey(card.exile))) {
      error('exile.invalid');
    }
    if (card.traits.any((t) => t.runtimeOnly)) error('trait.runtime');
    if (card.script.isNotEmpty) {
      if (rules.checkScript(card.program, kind: card.kind) case final issue?) {
        issues.add(_scriptError(card.id, card.script, issue));
      }
      if (card.program.target != null && card.choosesHand) {
        error('target.conflict');
      }
    }
    if (card.keywordLevels.length > KeywordLibrary.maxBindings ||
        card.keywords.containsKey(ScriptKeyword.resistanceId)) {
      error('keyword.binding');
    }
    for (final e in card.keywordLevels.entries) {
      final def = rules.keywords[e.key];
      path = def?.name ?? e.key;
      if (def == null) {
        error('keyword.missing');
      } else if (e.value < 1 ||
          e.value > def.maxStacks ||
          !allowsKeyword(card.kind, def)) {
        error('keyword.binding');
      }
    }
    path = '';
    if (card.maneuver case final m?) {
      if (!m.supportedBy(rules.cards.containsKey)) {
        error('token.missing');
      }
      if (card.choosesHand || !m.accepts(card.kind)) error('trigger.invalid');
    }
    final unusable =
        card.token &&
        card.kind == CardKind.order &&
        (card.maneuver == Maneuver.sphere ||
            card.hasPassive(Passive.holdUntil)) &&
        card.cost == 60;
    if (card.cost < 0 || card.cost > creditLimit && !unusable) {
      error('cost.range');
    }
    if (card.operation < 0 || card.operation > creditLimit) {
      error('operation.range');
    }
    if (card.attack < 0 || card.attack > 30) error('attack.range');
    final isHq = card.kind == CardKind.headquarters;
    final unit = card.kind.isUnit;
    if (card.health < (isHq || unit ? 1 : 0) ||
        card.health > (isHq ? 99 : 30)) {
      error('health.range');
    }
    if (isHq && rules.factions[card.faction]?.allyOnly == true) {
      error('hq.ally');
    }
    if (card.rarity == Rarity.elite &&
        rules.factions[card.faction]?.allyOnly == true) {
      error('rarity.allyElite');
    }
    if (card.token && !unit && card.kind != CardKind.order) error('token.kind');
    if (card.traits.contains(Trait.cooperation) &&
        (card.token || (!unit && card.kind != CardKind.order))) {
      error('cooperation.invalid');
    }
    if (card.traits.contains(Trait.covert) &&
        (!unit || card.traits.contains(Trait.smoke))) {
      error('covert.invalid');
    }
    if (card.traits.contains(Trait.smoke) &&
        (!unit ||
            card.kind == CardKind.fighter ||
            card.traits.contains(Trait.guard))) {
      warn('smoke.invalid');
    }
    if (card.abilities
            .expand((a) => a.effects)
            .where((e) => e.type == EffectType.link)
            .length >
        1) {
      error('link.duplicate');
    }
    if (card.resistance < 0 ||
        card.resistance > 99 ||
        (card.resistance > 0) != card.traits.contains(Trait.resistance) ||
        (card.resistance != 0 && !unit)) {
      error('resistance.invalid');
    }
    if (card.armor < 0 ||
        card.armor > 3 ||
        (card.armor > 0) != card.traits.contains(Trait.armor)) {
      error('armor.invalid');
    }
    if (!unit &&
        !isHq &&
        (card.attack != 0 ||
            card.operation != 0 ||
            card.health != 0 ||
            card.traits.any(
              (trait) =>
                  trait != Trait.cooperation &&
                  !(trait == Trait.salvage && card.kind == CardKind.order),
            ))) {
      error('spell.stats');
    }
    if (!unit &&
        !isHq &&
        card.abilities.isEmpty &&
        card.maneuver == null &&
        !rules
            .programs(card)
            .any(
              (b) => b.code.handlers.any(
                (h) => !ScriptApi.queries.contains(h.event),
              ),
            )) {
      error('spell.empty');
    }
    if (card.cost == 0 && !card.token && !isHq) warn('cost.free');
    if (unit &&
        !card.token &&
        card.cost > 0 &&
        card.attack + card.health > card.cost * 3 + 5) {
      warn('stats.high');
    }
    if (card.abilities.length > 16) error('tree.large');

    void condition(Condition? c, int depth) {
      if (depth > 10) {
        error('tree.deep');
        return;
      }
      switch (c) {
        case null:
          return;
        case Group(:final children, :final join):
          if (children.isEmpty ||
              (join == Junction.not && children.length != 1)) {
            error('group.arity');
          }
          if (children.length > 16) error('tree.large');
          for (final child in children) {
            condition(child, depth + 1);
          }
        case Check():
          if ((c.test == Predicate.marks || c.test == Predicate.namedUnits) &&
              !validLabel(c.key)) {
            error('advanced.name');
          }
          if ((c.test == Predicate.marks ||
                  c.test == Predicate.namedUnits ||
                  c.test == Predicate.handSize ||
                  c.test == Predicate.capacity) &&
              (c.side == Allegiance.any || c.value < 0)) {
            error('value.range');
          }
          if (c.test == Predicate.kind && c.kind == null) {
            error('condition.kind');
          }
          if (c.test == Predicate.trait && c.trait == null) {
            error('trait.missing');
          }
          if (c.value.abs() > 999) error('value.range');
          if (c.test == Predicate.knownCards &&
              (c.value < 0 || c.value > handLimit)) {
            error('knownCards.range');
          }
      }
    }

    for (final mode in [Branch.choice, Branch.random]) {
      final n = card.abilities.where((a) => a.branch == mode).length;
      if (n == 0) continue;
      if (n < 2 ||
          n > 6 ||
          isHq ||
          card.kind == CardKind.counter ||
          card.maneuver != null ||
          card.choosesHand ||
          mode == Branch.choice &&
              card.abilities.any((a) => a.branch == Branch.random)) {
        error('advanced.options');
      }
    }
    final program = _ProgramLint(card, rules, error, warn);
    var intelTotal = 0;
    for (final (index, a) in card.abilities.indexed) {
      path = '${index + 1}';
      if (!allowsTrigger(card.kind, a.trigger, lifetime: a.lifetime)) {
        error('trigger.invalid');
      }
      if (a.skill.isNotEmpty && !validLabel(a.skill)) error('advanced.name');
      if (a.branch == Branch.fallback &&
          (index == 0 ||
              card.abilities[index - 1].trigger != a.trigger ||
              card.abilities[index - 1].branch != Branch.sequence ||
              card.abilities[index - 1].condition == null ||
              a.condition != null)) {
        error('advanced.fallback');
      }
      if ((a.branch == Branch.choice || a.branch == Branch.random) &&
          (a.trigger != Trigger.deploy ||
              a.condition != null ||
              a.effects.any(
                (e) => e.selector.target == Target.manual || e.choosesHand,
              ))) {
        error('advanced.branch');
      }
      condition(a.condition, 1);
      if (a.extended) program.ability(a);
      if (a.effects.isEmpty) error('effects.empty');
      if (a.effects.length > 32) error('tree.large');
      for (final (i, e) in a.effects.indexed) {
        path = '${index + 1}.${i + 1}';
        if (a.extended) program.effect(a, e, i);
        final target = e.selector.target;
        if (target == Target.manual &&
            (a.trigger != Trigger.deploy || isHq || card.token && unit)) {
          error('manual.timing');
        }
        if (e.selector.maxAttack case final cap?) {
          if (cap < 0 || cap > 99) error('value.range');
        }
        if (e.type == EffectType.promote &&
            (!unit ||
                target != Target.self ||
                a.trigger == Trigger.death ||
                e.amount < 0 ||
                e.amount > 30 ||
                e.defense < 1 ||
                e.defense > 30)) {
          error('promote.invalid');
        }
        if (e.type == EffectType.destroy ||
            e.type == EffectType.barrage ||
            e.type == EffectType.erase) {
          if (e.selector.includeHq ||
              target == Target.ownHq ||
              target == Target.enemyHq ||
              e.selector.kind == CardKind.headquarters) {
            error('sweep.invalid');
          }
        }
        if ((e.type == EffectType.grant || e.type == EffectType.remove) &&
            e.trait?.runtimeOnly == true) {
          error('trait.runtime');
        }
        if (e.type == EffectType.convert) {
          final into = rules.cards[e.token];
          if (into == null ||
              into.kind == CardKind.headquarters ||
              (e.scope.board && !into.kind.isUnit)) {
            error('convert.result');
          }
          final sel = e.selector;
          if (sel.includeHq ||
              (e.scope.board
                  ? target == Target.ownHq ||
                        target == Target.enemyHq ||
                        (sel.kind != null && !sel.kind!.isUnit)
                  : target != Target.self ||
                        sel.kind != null ||
                        sel.trait != null) ||
              (e.choosesHand &&
                  (sel.side == Allegiance.enemy ||
                      a.trigger != Trigger.deploy ||
                      isHq ||
                      card.token))) {
            error('convert.target');
          }
          final limit = e.scope.counted ? (e.scope.hand ? handLimit : 39) : 1;
          if (e.amount < 1 || e.amount > limit) error('value.range');
        } else if (e.scope != ConvertScope.unit) {
          error('convert.target');
        }
        if (e.type == EffectType.intel) {
          intelTotal += e.amount;
          if (e.amount < 1 || intelTotal > 3 || target != Target.self) {
            error('intel.invalid');
          }
        }
        if (e.type == EffectType.control &&
            (e.selector.includeHq ||
                e.selector.kind == CardKind.headquarters ||
                e.selector.side == Allegiance.ally ||
                !const {
                  Target.manual,
                  Target.source,
                  Target.randomEnemy,
                  Target.allEnemies,
                }.contains(target) ||
                target == Target.manual &&
                    e.selector.side != Allegiance.enemy)) {
          error('control.invalid');
        }
        if ((e.type == EffectType.grant || e.type == EffectType.remove) &&
            e.trait == Trait.cooperation) {
          error('cooperation.invalid');
        }
        if (e.type == EffectType.link &&
            (!unit ||
                a.trigger != Trigger.deploy ||
                target != Target.manual ||
                e.selector.side != Allegiance.ally ||
                e.selector.includeHq ||
                e.amount < 1 ||
                e.selector.kind == CardKind.headquarters)) {
          error('link.target');
        }
        if (e.type == EffectType.mark &&
            (!validLabel(e.key) || e.amount == 0)) {
          error('advanced.mark');
        }
        if (e.type == EffectType.create) {
          if (!a.extended) {
            final target = rules.cards[e.token];
            if (target == null || target.kind == CardKind.headquarters) {
              error('token.missing');
            }
          }
          if (e.amount < 1 || e.amount > handLimit) error('value.range');
        }
        if (e.type == EffectType.summon) {
          final token = rules.cards[e.token];
          if (token == null || !token.token || !token.kind.isUnit) {
            error('token.missing');
          }
          if (e.token == card.id) warn('token.recursion');
        }
        if (e.type == EffectType.cancel && !a.trigger.isReaction) {
          error('cancel.timing');
        }
        if ((e.type == EffectType.grant || e.type == EffectType.remove) &&
            e.trait == null) {
          error('trait.missing');
        }
        if ((e.type.changesSlots && (e.amount < 1 || e.amount > creditLimit)) ||
            e.amount.abs() > 99 ||
            e.defense.abs() > 30 ||
            (const {
                  EffectType.draw,
                  EffectType.summon,
                  EffectType.damage,
                  EffectType.barrage,
                  EffectType.heal,
                }.contains(e.type) &&
                e.amount < 1) ||
            (e.type == EffectType.grant &&
                e.trait?.stacked == true &&
                (e.amount < 1 || (e.trait == Trait.armor && e.amount > 3)))) {
          error('value.range');
        }
        final needsPiece =
            !(e.type == EffectType.convert && !e.scope.board) &&
            e.type.boardEffect;
        if (needsPiece &&
            (target == Target.self || target == Target.adjacent) &&
            !unit &&
            !a.granted &&
            !isHq) {
          warn('target.absent');
        }
        if (needsPiece && target == Target.self && a.trigger == Trigger.death) {
          warn('target.absent');
        }
        if (a.trigger == Trigger.hurt &&
            e.type == EffectType.damage &&
            target == Target.self) {
          warn('trigger.recursion');
        }
      }
    }
    path = '';
    final choices = card.choices.toList();
    final sides = choices
        .map((c) => c.side)
        .where((s) => s != Allegiance.any)
        .toSet();
    final kinds = choices.map((c) => c.kind).whereType<CardKind>().toSet();
    if (sides.length > 1 ||
        kinds.length > 1 ||
        kinds.contains(CardKind.headquarters) &&
            choices.any((c) => !c.includeHq)) {
      error('target.conflict');
    }
    if (kinds.any((k) => k == CardKind.order || k == CardKind.counter)) {
      error('manual.empty');
    }
    return issues;
  }
}
