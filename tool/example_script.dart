import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';

/// A complete 39-card relay race written entirely in the workshop language.
/// IDs, event names and win conditions here have no host-side special cases.
void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  var pack = base.newMod(
    const ModProfile(
      id: 'signalIsles',
      title: '信号群岛',
      author: 'LSCards',
      summary: '灯塔接力赛。通过部署和进入前线收集信号，先集齐 6 点向敌方总部发起一次 20 点打击。可直接查看并改写总部、卡牌与三个共享词条的代码。',
    ),
    const FactionProfile(
      id: 'relay',
      title: '群岛通信队',
      headquarters: '主灯塔',
      color: 0x127871,
    ),
    template: 'tide',
    starter: true,
  );
  final cards = pack.rules.cards.values.where((c) => c.collectible).toList();
  final radio = ScriptKeyword(
    id: 'radio',
    name: '发报',
    maxStacks: 3,
    description: '部署时发送 {n} 点信号。进入前线时再发送 1 点。',
    source: '''on deploy {
  emit("发报", level);
}

on enterFront {
  emit("发报", 1);
}''',
  );
  final echo = ScriptKeyword(
    id: 'echo',
    name: '回声',
    maxStacks: 2,
    description: '其他友军每发报两次，自身获得 {n} 攻击力。',
    source: '''on signal("发报") when source != self && has(source, "radio") {
  add(self, "回声次数", 1);
  if get(self, "回声次数") % 2 == 0 {
    buff(self, level, 0);
  }
}''',
  );
  final hull = ScriptKeyword(
    id: 'bulkhead',
    name: '隔舱',
    maxStacks: 2,
    description: '防御未受损时，本次受到的伤害减少 {n} 点。',
    source: '''on incoming when !self.wounded {
  return max(0, value - level);
}''',
  );
  pack = pack.withKeywords([radio, echo, hull]);
  const command = '''fn 点亮(增量: int) {
  add(me, "信号", 增量);
  let 总量 = get(me, "信号");
  trace(总量);
  if 总量 >= 6 {
    add(me, "信号", -6);
    damage(enemyHQ, 20);
  }
}

on signal("发报") {
  点亮(value);
}

on turnStart when allies.length >= 3 {
  点亮(1);
}''';
  final hq = CardDraft.load(pack, 'relay.hq');
  pack = hq
      .withProgram(command)
      .copyWith(
        automatic: false,
        text: '每累计 6 点信号，对敌方总部造成 20 点伤害。己方回合开始时，若有至少 3 个友方单位，获得 1 点信号。',
      )
      .apply(pack, '');

  void write(
    int number,
    String title,
    int cost,
    CardKind kind, {
    int attack = 0,
    int defense = 0,
    int signal = 0,
    int echoes = 0,
    int protection = 0,
    String script = '',
    String text = '',
  }) {
    final draft = CardDraft.load(pack, cards[number - 1].id);
    final card = draft.card.copyWith(
      kind: kind,
      attack: attack,
      health: defense,
      cost: cost,
      operation: kind.isUnit ? 1 : 0,
      traits: const [],
      armor: 0,
      resistance: 0,
      abilities: const [],
      script: script,
      keywords: {
        if (signal > 0) radio.id: signal,
        if (echoes > 0) echo.id: echoes,
        if (protection > 0) hull.id: protection,
      },
    );
    pack = draft
        .copyWith(title: title, card: card, automatic: false, text: text)
        .apply(pack, '');
  }

  write(
    1,
    '潮线报务员',
    1,
    CardKind.infantry,
    attack: 1,
    defense: 2,
    signal: 1,
    echoes: 1,
  );
  write(
    2,
    '雾笛哨兵',
    1,
    CardKind.infantry,
    attack: 2,
    defense: 1,
    signal: 1,
    script: 'on death { draw(me, 1); }',
    text: '亡计，抽 1 张牌。',
  );
  write(
    3,
    '引水小队',
    1,
    CardKind.infantry,
    attack: 1,
    defense: 3,
    signal: 1,
    script: '''on entry {
  return min(2, count(others, "radio"));
}''',
    text: '入场时每有一个其他发报友军，获得 1 防御，最多 2 点。',
  );
  write(
    4,
    '流星通信车',
    2,
    CardKind.tank,
    attack: 2,
    defense: 2,
    signal: 2,
    script: '''on deploy {
  for u in others {
    if u.wounded { heal(u, 1); }
  }
}''',
    text: '部署，为所有受伤的其他友军各补充 1 防御。',
  );
  write(
    5,
    '海风巡察机',
    2,
    CardKind.fighter,
    attack: 2,
    defense: 3,
    signal: 2,
    echoes: 1,
  );
  write(
    6,
    '灯船守备队',
    2,
    CardKind.infantry,
    attack: 1,
    defense: 4,
    signal: 2,
    protection: 1,
  );
  write(
    7,
    '群岛中继站',
    3,
    CardKind.artillery,
    attack: 3,
    defense: 2,
    signal: 3,
    script: '''on price when get(me, "信号") >= 3 {
  return value - 1;
}''',
    text: '己方信号达到 3 点时少消耗 1 指挥点。',
  );
  write(
    8,
    '护航装甲车',
    3,
    CardKind.tank,
    attack: 3,
    defense: 4,
    signal: 2,
    protection: 1,
    script: '''on deploy {
  for u in others {
    if has(u, "radio") && !has(u, "bulkhead") {
      grant(u, "bulkhead");
      break;
    }
  }
}''',
    text: '部署，使首个没有隔舱的其他发报友军获得隔舱 1。',
  );
  write(
    9,
    '联络灯火',
    1,
    CardKind.order,
    script: '''on deploy {
  emit("发报", 1);
  draw(me, 1);
}''',
    text: '发送 1 点信号，抽 1 张牌。',
  );
  write(
    10,
    '静默海峡',
    1,
    CardKind.counter,
    script: '''on enemyMarch when source != none && has(source, "radio") {
  add(foe, "信号", -2);
  pin(source);
}''',
    text: '敌方发报单位进入前线时，削减对方 2 点信号并压制该单位。',
  );

  pack = pack.change({
    'locale/zh_CN.json': jsonBytes({
      ...pack.locales['zh_CN']!,
      'preset.relay': '灯塔接力',
    }),
    'assets/presets.json': jsonBytes([
      {
        'faction': 'relay',
        'name': 'preset.relay',
        'copies': {for (final (i, c) in cards.indexed) c.id: i == 9 ? 3 : 4},
      },
    ]),
  });
  final deck = presets(pack, strict: true).single;
  deck.validate(base.withMod(pack).rules);
  const path = 'docs/examples/relay';
  File('$path.txt').writeAsStringSync('${deck.code}\n');
  Directory('build/examples').createSync(recursive: true);
  File('build/examples/relay.kpack').writeAsBytesSync(pack.encode());
  final one = CardDraft.load(pack, cards[0].id);
  File('$path.lscard').writeAsStringSync('${one.share(pack, base)}\n');
  File('$path.ls').writeAsStringSync('$command\n');
  stdout.writeln('${deck.name} · ${deck.cards.length} · ${pack.rulesHash}');
}
