import '../core/core.dart';
import '../pack/kpack.dart';
import 'session.dart';

typedef Trial = ({PlaySession session, KPack pack});

/// The table is private to this trial. Its synthetic targets do not become
/// collectible cards, alter the active rules hash, or enter match history.
Trial sandbox(KPack source, String testId, KPack fallback) {
  final test = source.rules[testId];
  final home =
      source.rules.factions[test.faction] ?? source.rules.mainFactions.first;
  final main = home.allyOnly ? source.rules.mainFactions.first : home;
  final other =
      source.rules.mainFactions.where((f) => f.id != main.id).firstOrNull ??
      main;
  final cards = <String, CardDef>{};
  final locale = {...?source.locales['zh_CN']};
  final looks = {...source.appearances};

  void retain(String id) {
    if (cards.containsKey(id)) return;
    final def = source.rules[id];
    cards[id] = def;
    if (def.maneuver case final rule?) {
      for (final dep in rule.dependencies) {
        retain(dep);
      }
      if (const {
        Maneuver.base,
        Maneuver.distance,
        Maneuver.allied,
      }.contains(rule)) {
        for (final c in source.rules.cards.values) {
          if (c.faction == 'china' && c.collectible) retain(c.id);
        }
      }
    }
    for (final a in def.abilities) {
      for (final e in a.effects) {
        if (e.referencesCard) retain(e.token!);
      }
    }
  }

  for (final faction in source.rules.mainFactions) {
    retain(faction.hq);
  }
  retain(testId);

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

  final pack = source.change({
    'rules/cards.json': jsonBytes(cards.values.map((c) => c.toJson()).toList()),
    'locale/zh_CN.json': jsonBytes(locale),
    'assets/appearance.json': jsonBytes(
      looks.map((k, v) => MapEntry(k, v.toJson())),
    ),
  });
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
  final table = MatchState(
    phase: Phase.battle,
    active: Side.a,
    turn: 5,
    nextUid: 9,
    rng: 0x58ae0d,
    a: Commander(
      faction: main.id,
      credits: startingCredits,
      capacity: startingCredits,
      hand: [if (!hq) testId, friend.id, if (!hq) testId],
      deck: List.generate(12, (i) => hq || i.isOdd ? friend.id : testId),
    ),
    b: Commander(
      faction: other.id,
      credits: 5,
      capacity: 5,
      hand: [order.id, fighter.id],
      deck: List.filled(12, order.id),
    ),
    pieces: [
      place(1, Side.a, hq ? testId : main.hq, 2),
      place(2, Side.b, other.hq, 2),
      place(3, Side.b, guard.id, 1),
      place(4, Side.b, armor.id, 0),
      place(5, Side.b, gun.id, 4),
      place(6, Side.b, front.id, 2).copyWith(lane: Lane.front),
      place(7, Side.a, friend.id, 4).copyWith(health: 3),
      place(8, Side.b, fighter.id, 3),
    ],
  );
  final opening = table.copyWith(
    a: table.a.copyWith(formation: table.startingFormation(pack.rules, Side.a)),
  );
  return (session: PlaySession.sandbox(pack, opening), pack: pack);
}
