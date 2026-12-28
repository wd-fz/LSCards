import 'dart:convert';

import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  const a = Side.a, b = Side.b;
  CardDef spellWith(String source, {String id = 'code'}) =>
      spell(id, []).copyWith(script: source, abilities: []);
  GameEngine build(List<CardDef> cards, [List<ScriptKeyword> defs = const []]) {
    final all = [...baseCards, ...cards];
    final book = RuleBook(
      cards: all,
      factions: [const Faction('n', 'hq')],
      keywords: defs,
    );
    for (final c in cards) {
      expect(c.program.problem, isNull, reason: c.script);
      expect(
        c.program.validate(
          keyword: false,
          knownKeyword: book.knownKeyword,
          cardKind: (id) => all.where((x) => x.id == id).firstOrNull?.kind,
          kind: c.kind,
        ),
        isNull,
        reason: c.script,
      );
    }
    for (final d in defs) {
      expect(d.program.problem, isNull, reason: d.source);
    }
    return GameEngine(book);
  }

  test('中文变量、函数、分支、可变局部量和循环控制，诊断不进入回放', () {
    final game = build([
      spellWith('''
fn 估价(u: unit, n: int): int {
  if u.attack >= 4 { return 2 * n; }
  return n;
}
on deploy {
  var 总计 = 0;
  for 敌 in enemies {
    if 敌.air { continue; }
    总计 += 估价(敌, 1);
  }
  repeat 8 {
    if 总计 >= 5 { break; }
    总计 += 1;
  }
  trace(总计);
  damage(enemyHQ, 总计);
}'''),
    ]);
    final s = arena(
      hand: ['code'],
      pieces: [
        unit(3, b, 'tank', 0),
        unit(4, b, 'plane', 1),
        unit(5, b, 'trap', 3),
      ],
    );
    final trace = <RuleTrace>[];
    final t = game.apply(s, a, const Play(0), trialTrace: trace);
    expect(t.accepted, isTrue);
    expect(t.state.piece(2)!.health, 4);
    final lines = trace.map((e) => e.script).nonNulls.toList();
    expect(lines.where((x) => x.operation == 'trace').single.display, '5');
    expect(lines.where((x) => x.operation == 'return').map((x) => x.display), [
      '1',
      '2',
    ]);
    expect(lines.first.event, 'deploy');
    final replay = act(s, const Play(0), game: game);
    expect(t.state.hash, replay.state.hash);
    expect(
      t.events.map((e) => e.toJson()),
      replay.events.map((e) => e.toJson()),
    );
  });

  test('费用、筛选与行动使用相同快照，先选目标再根据场面结算', () {
    final game = build([
      spellWith('''
target enemy where target.attack > 3 && target.ground;
on price { return value - me.handSize; }
on deploy {
  let n = min(2, target.defense);
  damage(target, n);
  heal(hq, n);
}''').copyWith(cost: 3),
    ]);
    final s = arena(
      cp: 1,
      hand: ['code', 'foot'],
      pieces: [unit(3, b, 'foot', 0), unit(4, b, 'trap', 1)],
    );
    for (final invalid in [null, 3, 1, 2, 99]) {
      final t = game.apply(s, a, Play(0, target: invalid));
      expect(t.accepted, isFalse);
      expect(t.state, same(s));
    }
    final t = act(s, const Play(0, target: 4), game: game);
    expect(t.state.a.credits, 0);
    expect(t.state.piece(4)!.health, 2);
    expect(t.state.piece(1)!.health, 11);
  });

  test('自建词条在多张牌共享，层数、召唤、入场与受伤前钩子使用同一份定义', () {
    final def = ScriptKeyword(
      id: '壁垒',
      name: '壁垒',
      maxStacks: 4,
      source: '''on entry { return level; }
on incoming { return max(0, value - level); }
on activate { buff(self, level, 0); }''',
    );
    final game = build(
      [
        card('a', CardKind.infantry).withKeyword(def.id, 1),
        card('b', CardKind.tank).withKeyword(def.id, 2),
        spellWith('''
on deploy {
  let u = summon(me, "b");
  grant(u, "壁垒", 99);
  activate(u, "壁垒");
  remove(u, "壁垒", 1);
  for x in allies { damage(x, 4); }
  set(me, "稽核", count(allies, "壁垒"));
}'''),
      ],
      [def],
    );
    final s = act(
      arena(hand: ['a', 'code']),
      const Play(0, slot: 0),
      game: game,
    ).state;
    expect(s.piece(20)!.health, 5);
    final x = act(s, const Play(0), game: game).state;
    expect(x.a.campaign['mod:稽核'], 2);
    expect(x.piece(20)!.health, 2);
    final u = x.piece(21)!;
    expect((u.attack, u.health, u.stacks(def.id)), (7, 5, 3));
    final loaded = MatchState.fromJson(
      asJson(jsonDecode(jsonEncode(x.toJson()))),
    );
    expect(loaded.hash, x.hash);
    expect(loaded.piece(21)!.stacks(def.id), 3);
    final book = RuleBook.fromJson(game.rules.toJson());
    expect(book.keywords[def.id]!.source, def.source);
    expect(book['a'].keywordLevels, {def.id: 1});
  });

  test('自定义层数事件接收实际增量与移除后的 0，静默初始绑定，抑制不重复触发', () {
    final sig = ScriptKeyword(
      id: 'pulse',
      name: '脉冲',
      maxStacks: 3,
      source: '''
on stacksChanged when value > 0 { add(me, "增加", value); }
on stacksChanged when value < 0 {
  add(me, "减少", -value);
  if level == 0 { draw(me, 1); }
}''',
    );
    final g = build(
      [
        card('tower', CardKind.infantry).withKeyword('pulse', 1),
        spellWith('''
on deploy {
  let u = allies[0];
  grant(u,"pulse",5);
  grant(u,"pulse",1);
  remove(u,"pulse",1);
  remove(u,"pulse");
  grant(u,"pulse");
  suppress(u);
}'''),
      ],
      [sig],
    );
    final s = act(
      arena(hand: ['tower', 'code']),
      const Play(0, slot: 0),
      game: g,
    ).state;
    final t = act(s, const Play(0), game: g).state;
    expect(t.a.hand, ['foot']);
    expect(t.a.marks('增加'), 3);
    expect(t.a.marks('减少'), 3);
    expect(t.piece(20)!.stacks('pulse'), 0);
  });

  test('脚本转换、接管、钳击和设定属性沿用战局单位标识', () {
    final g = build([
      card('by', CardKind.infantry).copyWith(
        script: '''
target enemy
on deploy {
  let u = target;
  convert(u,"gun");
  control(u);
  setAttack(u,5);
  setDefense(u,12);
  setOperation(u,0);
  link(u,2);
}''',
      ),
    ]);
    final s = arena(hand: ['by'], pieces: [unit(3, b, 'foot', 0)]);
    final step = act(s, const Play(0, slot: 0, target: 3), game: g);
    final u = step.state.piece(3)!;
    expect(RuleBook.printId(u.cardId), 'gun');
    expect(
      (u.owner, u.attack, u.health, g.rules[u.cardId].operation),
      (a, 7, 12, 0), // 设为 5，再由钳击各加 2。
    );
    expect(u.links, {20: 2});
    expect(step.state.piece(20)!.links, {3: 2});
    expect(step.events.where((e) => e.type == EventType.convert), hasLength(1));
  });

  test('旧抵抗牌直接读取词条库的程序，未覆盖时仍使用旧规则', () {
    final c = card('x', CardKind.infantry).withKeyword('resistance', 2);
    final changed = ScriptKeyword.resistance.copyWith(
      name: '护航',
      source: 'on entry { return level * 2; }',
    );
    for (final def in [null, changed]) {
      final game = build([c], [?def]);
      final s = arena(hand: ['x']);
      final t = act(s, const Play(0, slot: 0), game: game);
      expect(t.state.piece(20)!.health, def == null ? 2 : 8);
      expect(game.rules.keywords.length, 1);
      expect(game.rules.definitions.length, def == null ? 0 : 1);
    }
  });

  test('计数与信号只传播给己方，动态授予和移除会改变订阅，同名状态跨区域隔离', () {
    final keyword = ScriptKeyword(
      id: '集结',
      name: '集结',
      maxStacks: 4,
      source: '''on signal("鸣笛") when value > 0 {
  add(self, "航次", value + level);
  add(me, "航次", 1);
}''',
    );
    final game = build(
      [
        card('v', CardKind.infantry).withKeyword('集结', 2),
        spellWith('''on deploy {
  let u = allies[0];
  grant(u, "集结");
  emit("鸣笛", 2);
  remove(u, "集结");
  emit("鸣笛", 1);
}'''),
      ],
      [keyword],
    );
    final x = act(
      arena(
        hand: ['code'],
        pieces: [
          unit(3, a, 'foot', 0),
          unit(4, a, 'v', 1, game: game),
          unit(5, b, 'v', 0, game: game),
        ],
      ),
      const Play(0),
      game: game,
    ).state;
    expect(x.piece(3)!.mark('mod:航次'), 3);
    expect(x.piece(3)!.stacks('集结'), 0);
    expect(x.piece(4)!.mark('mod:航次'), 7);
    expect(x.a.campaign['mod:航次'], 3);
    expect(x.b.campaign, isEmpty);
    expect(x.piece(5)!.mark('mod:航次'), 0);
  });

  test('反制未满足 when 时保持隐藏，满足才取消', () {
    final game = build([
      card('watch', CardKind.counter).copyWith(
        script: '''on enemyPlay when playedKind == "tank" {
  cancel();
  damage(enemyHQ, 2);
}''',
      ),
    ]);
    final s = arena(hand: ['foot', 'tank'], secrets: ['watch']);
    final t = act(s, const Play(0, slot: 0), game: game);
    expect(t.state.b.secrets, ['watch']);
    expect(t.state.piece(20), isNotNull);
    final x = act(t.state, const Play(0, slot: 1), game: game).state;
    expect(x.b.secrets, isEmpty);
    expect(x.piece(21), isNull);
    expect(x.piece(1)!.health, 7);
  });

  test('反制按实际被攻击、被指令指定的总部触发，激活另一张反制不泄露', () {
    final protect = card('protect', CardKind.counter).copyWith(
      script: """
on enemyAttack when target == hq && source.attack >= 3 { cancel(); }
on enemyPlay when target == hq { cancel(); }""",
    );
    final any = card(
      'any',
      CardKind.counter,
    ).copyWith(script: 'on enemyPlay { cancel(); }');
    final g = build([
      protect,
      any,
      spellWith('target enemyAll; on deploy { damage(target, 3); }'),
    ]);
    final fired = act(
      arena(pieces: [unit(3, a, 'gun', 0)], secrets: ['protect']),
      const Attack(3, 2),
      game: g,
    );
    expect(fired.state.b.secrets, isEmpty);
    expect(fired.state.piece(2)!.health, 9);
    expect(fired.events.where((e) => e.type == EventType.cancel), hasLength(1));
    final order = act(
      arena(hand: ['code'], secrets: ['protect']),
      const Play(0, target: 2),
      game: g,
    );
    expect(order.state.b.secrets, isEmpty);
    expect(order.state.piece(2)!.health, 9);
    final concealed = act(
      arena(hand: ['protect'], secrets: ['any']),
      const Play(0),
      game: g,
    );
    expect(concealed.state.b.secrets, ['any']);
    expect(concealed.state.a.secrets, ['protect']);
    expect(concealed.events.where((e) => e.type == EventType.reveal), isEmpty);
  });

  test('击毁后的脚本读取最后已知目标，不能再改写已离场单位', () {
    final g = build([
      card('shooter', CardKind.artillery).copyWith(
        script: """
on kill when target != none && !target.alive {
  set(me, "战果", target.attack);
  heal(target, 999);
}
on afterAttack when target.id == "foot" { add(me, "射击", 1); }""",
      ),
    ]);
    final t = act(
      arena(
        pieces: [
          unit(3, a, 'shooter', 0, game: g),
          unit(4, b, 'foot', 0).copyWith(health: 1),
        ],
      ),
      const Attack(3, 4),
      game: g,
    );
    expect(t.state.a.marks('战果'), 3);
    expect(t.state.a.marks('射击'), 1);
    expect(t.state.piece(4), isNull);
  });

  test('可复现的随机、空引用和短路', () {
    final game = build([
      spellWith('''
on deploy {
  let u = pick(others);
  if u == none || (5 / u.attack > 1) {
    let x = shuffle(enemies)[0];
    damage(x, 1 + roll(2));
  }
  if enemies[77] == none { draw(me, 1); }
}'''),
    ]);
    final s = arena(
      hand: ['code'],
      pieces: [unit(3, b, 'foot', 0), unit(4, b, 'foot', 1)],
    );
    final x = act(s, const Play(0), game: game).state;
    final y = act(s, const Play(0), game: game).state;
    expect(x.hash, y.hash);
    expect(x.rng, isNot(s.rng));
    expect(x.a.hand, ['foot']);
    expect(x.piece(3)!.health + x.piece(4)!.health, anyOf(6, 7));
  });

  test('运行期非法除法、超限循环、递归信号完整回滚，返回定位信息', () {
    for (final code in [
      'on price { return 3 / enemies.length; } on deploy { draw(me, 1); }',
      'on deploy { draw(me, 1); damage(hq, 3 / enemies.length); }',
      'on deploy { set(me, "帆", 12); repeat turn + 62 { draw(me, 1); } }',
      'on deploy { emit("帆", 1); }',
    ]) {
      final game = build([
        spellWith(code),
        card(
          'rx',
          CardKind.infantry,
        ).copyWith(script: 'on signal("帆") { emit("帆", value); }'),
      ]);
      final s = arena(
        hand: ['code'],
        pieces: [unit(3, a, 'rx', 0, game: game)],
      );
      final trace = <RuleTrace>[];
      final t = game.apply(s, a, const Play(0), trialTrace: trace);
      expect(t.accepted, isFalse, reason: code);
      expect(t.state, same(s));
      expect(trace.any((e) => e.script?.operation == 'error'), isTrue);
    }
  });

  test('编译期拒绝越权、错误类型、递归和带副作用的只读查询', () {
    for (final text in [
      'on deploy { open("file"); }',
      'on deploy { damage(hq, true); }',
      'on deploy { if 1 { trace(1); } }',
      'on deploy { let a = 1; let a = 2; }',
      'on deploy { let a = 1; if true { repeat 2 { a += 1; } } }',
      'on deploy { repeat 65 { trace(1); } }',
      'on deploy { var a = 1; a += "x"; }',
      'on price { if me.credits > 0 { return 1; } }',
      'on price { return roll(10); }',
      'on entry when turn > 1 { return 2; }',
      'on entry { return get(me, "foo"); }',
      'fn cost(): int { return me.credits; } on entry { return cost(); }',
      'fn noisy(): int { draw(me, 1); return 0; } on price { return noisy(); }',
      'fn f(): int { return g(); } fn g(): int { return f(); } on deploy { trace(f()); }',
      'target ally where roll(5) > 2; on deploy {}',
      'on deploy { break; }',
      'on deploy { let name = "guard"; grant(hq, name); }',
      'on deploy { trace(me.deck); }',
      'on deploy { trace(foe.secrets); }',
      'on deploy { trace(foe.hand); }',
      'on deploy { while true {} }',
      'on deploy { cancel(); }',
    ]) {
      final issue = CardScript.compile(text).problem;
      expect(issue, isNotNull, reason: text);
      expect(issue!.position(text).line, 1);
    }
  });

  test('击毁总部后手里仍有动态费用牌，双方视图和战绩都可读取', () {
    final game = build([
      spellWith(
        'on price { return value+1; } on deploy { draw(me,1); }',
        id: 'discount',
      ),
      spellWith('on deploy { damage(enemyHQ,20); }'),
    ]);
    final s = act(
      arena(hand: ['code', 'discount'], enemyHand: ['discount']),
      const Play(0),
      game: game,
    ).state;
    expect(s.phase, Phase.finished);
    for (final who in Side.values) {
      final v = game.view(s, who);
      expect(game.rules[v.hand.single].cost, 2);
      expect(v.winner, a);
      expect(v.legal, isEmpty);
    }
  });
}
