import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/advanced.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/description.dart';
import 'package:lscards/pack/kpack.dart';

/// A standalone workshop example. All decisions live in the exported card
/// data. No part of this tool is shipped with the app.
void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  var pack = base.newMod(
    const ModProfile(
      id: 'fogHarbor',
      title: '雾港来信',
      author: 'LSCards',
      summary: '在工坊修改联防、补给计数与部署选项，或用「雾港轮值」预组直接对战。',
    ),
    const FactionProfile(
      id: 'watch',
      title: '雾港警备队',
      headquarters: '引航塔',
      color: 0x237974,
    ),
    template: 'tide',
    starter: true,
  );
  final cards = pack.rules.cards.values.where((c) => c.collectible).toList();
  void edit(
    int index,
    String name,
    List<Ability> rules, {
    int? cost,
    int? attack,
    int? health,
  }) {
    final id = cards[index].id;
    final old = CardDraft.load(pack, id);
    final next = old.copyWith(
      title: name,
      automatic: true,
      card: old.card.copyWith(
        abilities: rules,
        traits: [],
        armor: 0,
        cost: cost,
        attack: attack,
        health: health,
      ),
    );
    final text = RuleText(
      (key, [a, b, c]) => base
          .lookup(key)!
          .replaceAll('{0}', '$a')
          .replaceAll('{1}', '$b')
          .replaceAll('{2}', '$c'),
      pack.name,
    );
    pack = next.apply(pack, text.card(next.card));
  }

  edit(0, '探雾哨', AdvancedRules.formation('联防'), cost: 1, attack: 2, health: 2);
  edit(1, '巡堤队', AdvancedRules.formation('联防'), cost: 2, attack: 2, health: 4);
  final plans = AdvancedRules.tactics(Branch.choice);
  edit(
    2,
    '机动中队',
    [
      plans.first.copyWith(skill: '掩护'),
      plans[1].copyWith(skill: '加固'),
      plans.last.copyWith(skill: '突进'),
    ],
    cost: 3,
    attack: 2,
    health: 3,
  );
  edit(
    3,
    '浮桥运输车',
    AdvancedRules.accumulate('补给', Trigger.deploy),
    cost: 2,
    attack: 2,
    health: 3,
  );
  edit(
    5,
    '物资转运班',
    AdvancedRules.accumulate('补给', Trigger.turnStart),
    cost: 3,
    attack: 1,
    health: 5,
  );
  edit(
    6,
    '呼叫支援',
    AdvancedRules.supply([cards[0].id, cards[2].id, cards[3].id]),
    cost: 1,
  );
  edit(7, '潮汐预报', AdvancedRules.tactics(Branch.random, unit: false), cost: 1);
  edit(
    8,
    '补给联络员',
    AdvancedRules.accumulate('补给', Trigger.enterFront),
    cost: 2,
    attack: 2,
    health: 2,
  );
  pack = pack.change({
    'locale/zh_CN.json': jsonBytes({
      ...pack.locales['zh_CN']!,
      'preset.watch': '雾港轮值',
    }),
    'assets/presets.json': jsonBytes([
      {
        'faction': 'watch',
        'name': 'preset.watch',
        'copies': {for (final (i, c) in cards.indexed) c.id: i == 7 ? 3 : 4},
      },
    ]),
  });
  final deck = presets(pack, strict: true).single;
  deck.validate(base.withMod(pack).rules);
  final single = CardDraft.load(pack, cards[2].id).share(pack, base);
  Directory('build/examples').createSync(recursive: true);
  File('build/examples/watch.kpack').writeAsBytesSync(pack.encode());
  File('docs/examples/watch.lscard').writeAsStringSync('$single\n');
  stdout.writeln(
    '${pack.name(pack.id)} · ${deck.name} · ${deck.cards.length} · ${pack.rulesHash}',
  );
  for (final c in cards) {
    stdout.writeln(
      '${pack.name(c.id)} · ${c.kind.name} · ${pack.description(c.id)}',
    );
  }
}
