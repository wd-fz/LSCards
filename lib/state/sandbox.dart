import '../core/core.dart';
import '../pack/kpack.dart';
import 'session.dart';

typedef TrialBoard = ({MatchState state, KPack pack, TrialSetup setup});

/// Fixtures only. No changes are saved to the workshop, an active pack or a
/// battle. Passing no overrides keeps the normal one-card trial layout.
final class TrialSetup {
  const TrialSetup({
    this.credits,
    this.capacity,
    this.theirCredits = 5,
    this.theirCapacity = 5,
    this.hp,
    this.theirHp,
    this.front = Side.b,
    this.copies = 2,
    this.seed = 0x58ae0d,
    this.support,
    this.enemy,
    this.sparringCard,
    this.casualties = 0,
    this.theirCasualties = 0,
    this.marks = const {},
    this.theirMarks = const {},
    this.empty = false,
  });
  final int? credits, capacity, hp, theirHp;
  final int theirCredits,
      theirCapacity,
      copies,
      seed,
      casualties,
      theirCasualties;
  final Side? front;
  final String? support, enemy, sparringCard;
  final Map<String, int> marks, theirMarks;
  final bool empty;
}

typedef Trial = ({PlaySession session, KPack pack});

/// The table is private to this trial. Its synthetic targets do not become
/// collectible cards, alter the active rules hash, or enter match history.
Trial sandbox(KPack source, String testId, KPack fallback) {
  final trial = trialBoard(source, testId, fallback);
  return (
    session: PlaySession.sandbox(trial.pack, trial.state),
    pack: trial.pack,
  );
}

TrialBoard trialBoard(
  KPack source,
  String testId,
  KPack fallback, {
  TrialSetup setup = const TrialSetup(),
}) {
  final test = source.rules[testId];
  final home =
      source.rules.factions[test.faction] ?? source.rules.mainFactions.first;
  final main = home.allyOnly ? source.rules.mainFactions.first : home;
  final other =
      source.rules.mainFactions.where((f) => f.id != main.id).firstOrNull ??
      main;
  // Include all the mod's real cards for discovery, sampling and copying.
  final cards = {...source.rules.cards};
  final locale = {...?source.locales['zh_CN']};
  final looks = {...source.appearances};

  CardDef target(
    String key,
    CardKind kind,
    int attack,
    int health, {
    List<Trait> traits = const [],
    bool friendly = false,
    List<Ability> abilities = const [],
  }) {
    final faction = friendly ? main.id : other.id;
    var id = 'trial.$key';
    while (source.rules.cards.containsKey(id)) {
      id = 't.$id';
    }
    final candidate = source.rules.cards.values
        .where((c) => c.faction == faction && c.kind == kind && !c.token)
        .firstOrNull;
    if (candidate != null) looks[id] = source.style(candidate.id);
    locale['name.$id'] =
        source.lookup('trial.$key') ?? fallback.lookup('trial.$key') ?? key;
    locale['text.$id'] =
        source.lookup('trial.info') ?? fallback.lookup('trial.info') ?? '';
    return cards[id] = CardDef(
      id: id,
      faction: faction,
      kind: kind,
      attack: attack,
      health: health,
      cost: 1,
      token: true,
      operation: kind.isUnit ? 1 : 0,
      traits: traits,
      armor: traits.contains(Trait.armor) ? 2 : 0,
      abilities: abilities,
    );
  }

  final guard = target('guard', CardKind.infantry, 1, 7, traits: [Trait.guard]);
  final armor = target('armor', CardKind.tank, 2, 8, traits: [Trait.armor]);
  final gun = target('gun', CardKind.artillery, 2, 5);
  final front = target('front', CardKind.infantry, 2, 6);
  final friend = target('friend', CardKind.infantry, 2, 5, friendly: true);
  final fighter = target('air', CardKind.fighter, 1, 4);
  final order = target(
    'order',
    CardKind.order,
    0,
    0,
    abilities: [
      Ability(Trigger.deploy, [
        const Effect(EffectType.damage, selector: Selector(Target.enemyHq)),
      ]),
    ],
  );

  final pack = source.forTrial(cards.values, locale, looks);
  final ally = setup.support ?? friend.id;
  final rival = setup.enemy ?? guard.id;
  final response = setup.sparringCard ?? order.id;
  if (!pack.rules[ally].kind.isUnit ||
      !pack.rules[rival].kind.isUnit ||
      pack.rules[response].kind == CardKind.headquarters) {
    throw const FormatException('Invalid trial card');
  }
  Piece place(int uid, Side owner, String card, int slot) =>
      Piece.deploy(uid, owner, pack.rules[card], slot, fresh: false);
  final hq = test.kind == CardKind.headquarters;
  // Leave room to see the supply effect in a one-card trial.
  final startingCredits =
      test.effects.any(
            (e) => e.type.addsSlots || e.type == EffectType.credits,
          ) &&
          test.cost <= naturalCreditLimit
      ? naturalCreditLimit
      : creditLimit;
  Piece headquarters(int uid, Side side, String id, int? hp) {
    final unit = place(uid, side, id, 2);
    if (hp == null) return unit;
    final health = hp.clamp(1, 999);
    return unit.copyWith(
      health: health,
      maxHealth: health > unit.maxHealth ? health : unit.maxHealth,
    );
  }

  Map<String, int> campaign(int casualties, Map<String, int> marks) => {
    if (casualties > 0) 'casualties': casualties.clamp(0, 999),
    for (final e in marks.entries)
      if (e.value > 0) 'mod:${e.key}': e.value.clamp(0, 999),
  };
  final table = MatchState(
    phase: Phase.battle,
    active: Side.a,
    turn: 5,
    nextUid: 9,
    rng: setup.seed.clamp(1, 0x7fffffff),
    a: Commander(
      faction: main.id,
      credits: (setup.credits ?? startingCredits).clamp(0, creditLimit),
      capacity: (setup.capacity ?? startingCredits).clamp(0, creditLimit),
      campaign: campaign(setup.casualties, setup.marks),
      lastLoss: setup.casualties > 0 ? ally : null,
      hand: [
        if (!hq) testId,
        ally,
        if (!hq)
          for (var n = 1; n < setup.copies.clamp(1, 4); n++) testId,
      ],
      deck: List.generate(12, (i) => hq || i.isOdd ? ally : testId),
    ),
    b: Commander(
      faction: other.id,
      credits: setup.theirCredits.clamp(0, creditLimit),
      capacity: setup.theirCapacity.clamp(0, creditLimit),
      campaign: campaign(setup.theirCasualties, setup.theirMarks),
      lastLoss: setup.theirCasualties > 0 ? rival : null,
      hand: [response, fighter.id],
      deck: List.filled(12, response),
    ),
    pieces: [
      headquarters(1, Side.a, hq ? testId : main.hq, setup.hp),
      headquarters(2, Side.b, other.hq, setup.theirHp),
      if (!setup.empty || setup.enemy != null) place(3, Side.b, rival, 1),
      if (!setup.empty) ...[
        place(4, Side.b, armor.id, 0),
        place(5, Side.b, gun.id, 4),
      ],
      if (setup.front case final side?)
        place(
          6,
          side,
          side == Side.a ? ally : front.id,
          2,
        ).copyWith(lane: Lane.front),
      if (!setup.empty || setup.support != null)
        setup.support == null
            ? place(7, Side.a, ally, 4).copyWith(health: 3)
            : place(7, Side.a, ally, 4),
      if (!setup.empty) place(8, Side.b, fighter.id, 3),
    ],
  );
  final opening = table.copyWith(
    a: table.a.copyWith(formation: table.startingFormation(pack.rules, Side.a)),
  );
  return (state: opening, pack: pack, setup: setup);
}
