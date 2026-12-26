import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

CardDef card(
  String id,
  CardKind kind, {
  int cost = 1,
  int op = 1,
  int power = 3,
  int hp = 4,
  int armor = 0,
  List<Trait> traits = const [],
  List<Ability> abilities = const [],
}) => CardDef(
  id: id,
  faction: 'n',
  kind: kind,
  cost: cost,
  operation: op,
  attack: power,
  health: hp,
  armor: armor,
  traits: traits,
  abilities: abilities,
);

CardDef spell(String id, List<Effect> effects, {Condition? condition}) => card(
  id,
  CardKind.order,
  abilities: [Ability(Trigger.deploy, effects, condition: condition)],
);

const manual = Selector(Target.manual, side: Allegiance.enemy);
const enemy = Selector(Target.enemyHq);
const own = Selector(Target.ownHq);
const cancel = Effect(EffectType.cancel);
const ping = Effect(EffectType.damage, selector: enemy);
const strike = Effect(EffectType.damage, selector: manual, amount: 3);

final baseCards = [
  card('hq', CardKind.headquarters, hp: 9, power: 0),
  card('foot', CardKind.infantry),
  card('tank', CardKind.tank, traits: [Trait.blitz]),
  card('gun', CardKind.artillery),
  card('plane', CardKind.fighter),
  card('bomb', CardKind.bomber),
  card('shield', CardKind.infantry, traits: [Trait.guard]),
  card('trap', CardKind.infantry, power: 5, traits: [Trait.ambush]),
  card('fog', CardKind.infantry, traits: [Trait.smoke]),
  card('armor', CardKind.tank, traits: [Trait.armor], armor: 2),
  card(
    'dead',
    CardKind.infantry,
    hp: 1,
    abilities: [
      Ability(Trigger.death, [
        ping,
      ], condition: const Check(Predicate.frontline, side: Allegiance.any)),
    ],
  ),
  card(
    'counter',
    CardKind.counter,
    abilities: [
      Ability(Trigger.enemyAttack, [
        cancel,
        const Effect(
          EffectType.damage,
          amount: 1,
          selector: Selector(Target.source),
        ),
      ]),
    ],
  ),
  card(
    'stop',
    CardKind.counter,
    abilities: [
      Ability(Trigger.enemyPlay, [
        cancel,
      ], condition: const Check(Predicate.kind, kind: CardKind.tank)),
    ],
  ),
  spell('strike', [strike]),
];

GameEngine engine([List<CardDef> extra = const []]) => GameEngine(
  RuleBook(
    cards: [...baseCards, ...extra],
    factions: [const Faction('n', 'hq')],
  ),
);
final e = engine();

Piece unit(
  int id,
  Side owner,
  String cardId,
  int slot, {
  bool front = false,
  GameEngine? game,
}) => Piece.deploy(
  id,
  owner,
  (game ?? e).rules[cardId],
  slot,
  fresh: false,
).copyWith(lane: front ? Lane.front : Lane.support);

MatchState arena({
  List<Piece> pieces = const [],
  List<String> hand = const [],
  int cp = 8,
  List<String> secrets = const [],
  List<String> enemyHand = const [],
  List<String> deck = const ['foot', 'gun'],
  int turn = 3,
  int hqSlot = 2,
}) => MatchState(
  a: Commander(faction: 'n', credits: cp, capacity: cp, hand: hand, deck: deck),
  b: Commander(
    faction: 'n',
    credits: 3,
    capacity: 3,
    secrets: secrets,
    hand: enemyHand,
    deck: ['plane', 'tank'],
  ),
  pieces: [
    unit(1, Side.a, 'hq', hqSlot),
    unit(2, Side.b, 'hq', hqSlot),
    ...pieces,
  ],
  rng: 12345,
  turn: turn,
  phase: Phase.battle,
  nextUid: 20,
);

Transition act(MatchState s, GameAction a, {GameEngine? game}) {
  final t = (game ?? e).apply(s, s.active, a);
  expect(
    t.accepted,
    isTrue,
    reason: '${a.toJson()} ${t.events.map((x) => x.toJson())}',
  );
  expect(t.state.revision, s.revision + 1);
  return t;
}

void illegal(MatchState s, GameAction a) {
  final result = e.apply(s, s.active, a);
  expect(result.state, same(s));
  expect(result.events.single.code, 'illegal');
}
