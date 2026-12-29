import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/description.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/rule_source.dart';

/// An independent workshop mod. None of its identifiers have meanings in
/// the engine. The same JSON can be edited via the workshop's text view.
void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  var pack = base.newMod(
    const ModProfile(
      id: 'nightRoute',
      title: '夜航信标',
      author: 'LSCards',
      summary: '部署和推进积累航标，消耗航标引导炮击。包含动态数值、共享限次、延迟救援与附加亡计示例。',
    ),
    const FactionProfile(
      id: 'buoy',
      title: '引航队',
      headquarters: '灯船站',
      color: 0x1d7481,
    ),
    template: 'tide',
    starter: true,
  );
  final cards = pack.rules.cards.values.where((c) => c.collectible).toList();
  void edit(
    int i,
    String name,
    List<Ability> rules, {
    required int cost,
    int? attack,
    int? health,
    CardKind? kind,
  }) {
    var d = CardDraft.load(pack, cards[i].id);
    if (kind != null) d = d.kind(kind);
    final card = d.card.copyWith(
      abilities: RuleSource.parse(RuleSource.encode(rules)),
      cost: cost,
      attack: attack,
      health: health,
      traits: [],
      armor: 0,
    );
    final words = RuleText(
      (key, [a, b, c]) => base
          .lookup(key)!
          .replaceAll('{0}', '$a')
          .replaceAll('{1}', '$b')
          .replaceAll('{2}', '$c'),
      pack.name,
    );
    pack = d
        .copyWith(card: card, title: name, automatic: true)
        .apply(pack, words.card(card));
  }

  const beacon = Effect(EffectType.mark, key: '航标');
  const draw = Effect(EffectType.draw);
  const target = Selector(Target.enemyHq);
  const own = Selector(Target.ownHq);
  const count = Formula(Metric.marks, key: '航标', cap: 4);
  edit(
    0,
    '布标员',
    [
      Ability(Trigger.deploy, [beacon]),
      Ability(Trigger.enterFront, [beacon]),
    ],
    cost: 1,
    attack: 1,
    health: 2,
  );
  edit(
    1,
    '潮汐观测站',
    [
      Ability(
        Trigger.allyDeploy,
        [beacon],
        skill: '观潮',
        limit: RepeatLimit.shared,
        condition: const Check(Predicate.kind, kind: CardKind.infantry),
      ),
    ],
    cost: 2,
    attack: 1,
    health: 4,
  );
  edit(
    2,
    '领航炮手',
    [
      Ability(
        Trigger.deploy,
        const [
          Effect(EffectType.damage, selector: target, amountFrom: count),
          Effect(EffectType.mark, key: '航标', amount: -2),
        ],
        skill: '定向射击',
        condition: const Check(Predicate.marks, key: '航标', value: 2),
      ),
      Ability(Trigger.deploy, [beacon], branch: Branch.fallback),
    ],
    cost: 3,
    attack: 2,
    health: 3,
  );
  edit(
    3,
    '岸线巡逻车',
    [
      Ability(Trigger.enterFront, const [
        Effect(
          EffectType.select,
          selector: Selector(
            Target.allEnemies,
            where: CardFilter(family: Family.land),
            shuffled: true,
            take: 2,
          ),
        ),
        Effect(EffectType.damage, selector: Selector(Target.previous)),
      ]),
    ],
    cost: 3,
    attack: 3,
    health: 3,
  );
  edit(
    4,
    '校射炮组',
    [
      Ability(Trigger.kill, const [Effect(EffectType.pieceMark, key: '校射')]),
      Ability(Trigger.turnStart, const [
        Effect(
          EffectType.damage,
          selector: target,
          amountFrom: Formula(Metric.selfMark, key: '校射', cap: 3),
        ),
      ]),
    ],
    cost: 3,
    attack: 2,
    health: 2,
  );
  edit(
    5,
    '近岸观察员',
    [
      Ability(
        Trigger.allyMarch,
        [beacon, draw],
        skill: '观潮',
        limit: RepeatLimit.shared,
      ),
    ],
    cost: 3,
    attack: 2,
    health: 4,
  );
  edit(6, '夜间接应', [
    Ability(
      Trigger.turnStart,
      const [Effect(EffectType.heal, selector: own, amount: 3), draw],
      lifetime: Lifetime.next,
      stackLimit: 1,
    ),
  ], cost: 1);
  edit(7, '交接航图', [
    Ability(
      Trigger.death,
      [draw],
      lifetime: Lifetime.granted,
      stackLimit: 1,
      bearer: const Selector(
        Target.allAllies,
        where: CardFilter(family: Family.land),
      ),
    ),
  ], cost: 2);
  edit(
    8,
    '破浪巡兵',
    [
      Ability(Trigger.passive, const [
        Effect(
          EffectType.passive,
          passive: Passive.discount,
          match: CardFilter(lane: Lane.front),
        ),
      ]),
      Ability(Trigger.deploy, const [
        Effect(
          EffectType.buff,
          amount: 0,
          defenseFrom: Formula(
            Metric.units,
            where: CardFilter(lane: Lane.front),
            cap: 3,
          ),
        ),
      ]),
    ],
    cost: 4,
    attack: 4,
    health: 3,
  );
  edit(
    9,
    '暗礁预警',
    [
      Ability(Trigger.enemyMarch, const [
        Effect(
          EffectType.damage,
          selector: Selector(Target.source),
          amountFrom: Formula(Metric.sourceOperation, offset: 2, cap: 4),
        ),
      ]),
    ],
    cost: 2,
    kind: CardKind.counter,
  );

  pack = pack.change({
    'locale/zh_CN.json': jsonBytes({
      ...pack.locales['zh_CN']!,
      'preset.buoy': '夜航编队',
    }),
    'assets/presets.json': jsonBytes([
      {
        'faction': 'buoy',
        'name': 'preset.buoy',
        'copies': {for (final (i, c) in cards.indexed) c.id: i == 7 ? 3 : 4},
      },
    ]),
  });
  final deck = presets(pack, strict: true).single;
  deck.validate(base.withMod(pack).rules);
  final sample = CardDraft.load(pack, cards[2].id);
  File('docs/examples/buoy.txt').writeAsStringSync('${deck.code}\n');
  Directory('build/examples').createSync(recursive: true);
  File('build/examples/buoy.kpack').writeAsBytesSync(pack.encode());
  File('docs/examples/buoy.lscard')
      .writeAsStringSync('${sample.share(pack, base)}\n');
  File('docs/examples/buoy.json')
      .writeAsStringSync('${RuleSource.encode(sample.card.abilities)}\n');
  stdout.writeln('${deck.name} · ${deck.cards.length} · ${pack.rulesHash}');
  for (final c in cards) {
    stdout.writeln('${pack.name(c.id)} · ${pack.description(c.id)}');
  }
}
