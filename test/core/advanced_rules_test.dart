import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/advanced.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:test/test.dart';

import '../../tool/test_archives.dart' show testArchive;

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final original = KPack.decode(
    testArchive('mods/deepshawn.kpack').readAsBytesSync(),
  );
  final mod = base.newMod(
    const ModProfile(id: 'squadron', title: '预备队'),
    const FactionProfile(
      id: 'coast',
      title: '海岸',
      color: 0x458991,
      headquarters: '海港',
    ),
    template: 'tide',
  );
  final blank = CardDraft.newUnit(mod, '侦察队');
  CardDraft draft(List<Ability> abilities) =>
      blank.copyWith(card: blank.card.copyWith(abilities: abilities));
  final id = blank.card.id;
  MatchState position(
    RuleBook rules,
    List<String> hand, {
    String nation = 'coast',
    List<Piece> extra = const [],
  }) {
    final hq = rules[rules.primary(nation).hq];
    return MatchState(
      a: Commander(
        faction: nation,
        hand: hand,
        credits: 10,
        capacity: 10,
        deck: List.filled(5, hand.first),
      ),
      b: Commander(faction: nation, credits: 10, capacity: 10),
      turn: 5,
      phase: Phase.battle,
      rng: 132,
      nextUid: 10,
      pieces: [
        Piece.deploy(1, Side.a, hq, 0),
        Piece.deploy(2, Side.b, hq, 0),
        ...extra,
      ],
    );
  }

  MatchState play(GameEngine game, MatchState s, Play p) {
    final t = game.apply(s, Side.a, p);
    expect(t.accepted, isTrue, reason: p.toJson().toString());
    final replay = game.apply(
      MatchState.fromJson(s.toJson()),
      Side.a,
      GameAction.fromJson(p.toJson()),
    );
    expect(replay.state.hash, t.state.hash);
    return t.state;
  }

  test('雾港来信可独立组牌，单卡可以转入其他阵营并在沙盒选择突进', () async {
    final demo = KPack.decode(
      testArchive('docs/examples/watch.kpack').readAsBytesSync(),
    );
    final deck = presets(demo, strict: true).single;
    expect(deck.cards, hasLength(39));
    expect(deck.inspect(base.withMod(demo).rules), isEmpty);
    expect(demo.rules.cards.values.any((c) => c.maneuver != null), isFalse);
    final file = File('docs/examples/watch.lscard');
    final incoming = CardDraft.fromCode(
      file.readAsStringSync(),
      pack: mod,
      base: base,
    ).forFaction(mod, 'coast');
    expect(incoming.inspect(mod), isEmpty);
    expect(incoming.card.options['plan.2']!.skill, '突进');
    final imported = incoming.apply(mod, incoming.text);
    final game = sandbox(imported, incoming.card.id, base).session;
    addTearDown(game.close);
    final r = await game.submit(const Play(0, slot: 0, option: 'plan.2'));
    expect(r.accepted, isTrue);
    expect(game.view!.piece(9)!.attack, 5);
  });

  test('独立工坊特性可随卡码、卡包和操作记录往返，拒绝漏选与越界选项', () {
    final d = draft(AdvancedRules.tactics(Branch.choice));
    final copied = CardDraft.fromCode(
      d.share(mod, base),
      pack: mod,
      base: base,
    );
    expect(copied.inspect(mod), isEmpty);
    final pack = copied.apply(mod, '');
    final restored = KPack.decode(pack.encode());
    expect(restored.rulesHash, pack.rulesHash);
    expect(
      restored.rulesHash,
      isNot(
        draft(AdvancedRules.tactics(Branch.random)).apply(mod, '').rulesHash,
      ),
    );
    expect(base.withMod(restored).rules[id].options.length, 3);
    expect(restored.rules.cards, hasLength(2));
    final engine = GameEngine(restored.rules);
    final s = position(restored.rules, [id]);
    for (final option in [null, 'plan.3', 'plan.01', 'japan.map']) {
      expect(
        engine.apply(s, Side.a, Play(0, slot: 0, option: option)).accepted,
        isFalse,
      );
    }
    for (var i = 0; i < 3; i++) {
      final next = play(engine, s, Play(0, slot: 0, option: 'plan.$i'));
      expect(next.rng, s.rng);
      expect(next.piece(10)!.attack, i == 2 ? 5 : 2);
      expect(next.piece(10)!.armor, i == 1 ? 1 : 0);
      expect(next.piece(10)!.has(Trait.guard), i == 0);
    }
    final ai = Opponent(restored.rules).choose(engine.view(s, Side.a));
    expect(engine.apply(s, Side.a, ai).accepted, isTrue);
  });

  test('自建阵营按名称识别其他单位，抑制与否则分支只结算一次', () {
    final p = draft(AdvancedRules.formation('联防')).apply(mod, '');
    final e = GameEngine(p.rules);
    final first = play(e, position(p.rules, [id, id]), const Play(0, slot: 0));
    expect(first.piece(10)!.health, 2);
    final second = play(e, first, const Play(0, slot: 1));
    expect(second.piece(11)!.health, 4);
    final hidden = position(
      p.rules,
      [id],
      extra: [
        Piece.deploy(3, Side.a, p.rules[id], 1).copyWith(suppressed: true),
      ],
    );
    expect(play(e, hidden, const Play(0, slot: 1)).piece(10)!.health, 2);
  });

  test('跨卡计数不触及原生战役变量，保存恢复后消耗三点抽两张', () {
    final p = draft(AdvancedRules.accumulate('discount', Trigger.deploy))
        .apply(mod, '');
    final e = GameEngine(p.rules);
    var s = position(p.rules, [id, id, id]);
    for (var i = 1; i <= 3; i++) {
      s = play(e, s, Play(0, slot: i - 1));
      expect(s.a.count('discount'), 0);
      expect(s.a.marks('discount'), i % 3);
      expect(s.b.marks('discount'), 0);
      expect(e.view(s, Side.a).me.marks, i == 3 ? isEmpty : {'discount': i});
    }
    expect(s.a.hand, hasLength(2));
    expect(s.a.campaign, isEmpty);
  });

  test('随机分支只走一次，间接召唤时也不需要客户端补操作', () {
    for (final mode in [Branch.random, Branch.choice]) {
      final token = blank.card.copyWith(
        id: 'helper',
        token: true,
        abilities: AdvancedRules.tactics(mode),
      );
      final t = blank.copyWith(card: token).apply(mod, '');
      final p = draft([
        Ability(Trigger.deploy, [
          const Effect(EffectType.summon, token: 'helper'),
        ]),
      ]).apply(t, '');
      final s = position(p.rules, [id]);
      final end = play(GameEngine(p.rules), s, const Play(0, slot: 0));
      final u = end.piece(11)!;
      expect(
        [u.attack == 5, u.has(Trait.guard), u.armor == 1].where((v) => v),
        hasLength(1),
      );
      expect(end.rng, isNot(s.rng));
    }
  });

  test('独立模组生成指令与单位，沙盒保留被引用牌，拒绝缺失依赖', () async {
    final order = blank.kind(CardKind.order);
    final t = order.apply(mod, '');
    final u = CardDraft.newUnit(t, '信使');
    final d = u.copyWith(
      card: u.card.copyWith(abilities: AdvancedRules.supply([id, u.card.id])),
    );
    expect(d.inspect(mod).map((i) => i.code), contains('token.missing'));
    final test = sandbox(d.apply(t, ''), u.card.id, base);
    addTearDown(test.session.close);
    expect(test.pack.rules.cards.containsKey(id), isTrue);
    final next = await test.session.submit(
      const Play(0, slot: 0, option: 'plan.0'),
    );
    expect(next.accepted, isTrue);
    expect(test.session.view!.hand.last, id);
  });

  test('可展开的六个选项逐一对照原规则，原模组 197 条定义在工坊读取后保持不变', () {
    var special = 0;
    for (final c in original.rules.cards.values) {
      final d = CardDraft.load(original, c.id);
      expect(CardDef.fromJson(d.card.toJson()).toJson(), c.toJson());
      if (d.card.maneuver != null) special++;
    }
    expect(special, 121);
    for (final key in ['china.sabre', 'japan.liaison']) {
      final d = CardDraft.load(original, key);
      final m = d.card.maneuver!;
      final expanded = AdvancedRules.replaceSpecial(
        d,
        AdvancedRules.expand(m)!,
      );
      final next = KPack.decode(expanded.apply(original, '').encode());
      expect(next.rules[key].maneuver, isNull);
      expect(next.rulesHash, isNot(original.rulesHash));
      final s = position(original.rules, [key], nation: d.card.faction);
      final ids = m == Maneuver.sabreChoice
          ? ['guard', 'armor', 'attack']
          : m.dependencies;
      for (final (i, option) in ids.indexed) {
        final before = play(
          GameEngine(original.rules),
          s,
          Play(0, slot: 0, option: option),
        );
        final after = play(
          GameEngine(next.rules),
          s,
          Play(0, slot: 0, option: 'plan.$i'),
        );
        expect(after.toJson(), before.toJson(), reason: option);
      }
    }
  });

  test('体检拦截孤立否则、无效名称、混合选项和手动指向，合法条件不受影响', () {
    List<String> errors(List<Ability> a) =>
        draft(a)
            .inspect(mod)
            .where((i) => i.isError)
            .map((i) => i.code)
            .toList();
    const draw = Effect(EffectType.draw);
    final choices = AdvancedRules.tactics(Branch.choice);
    expect(errors([choices.first]), contains('advanced.options'));
    expect(
      errors([...choices, ...AdvancedRules.tactics(Branch.random)]),
      contains('advanced.options'),
    );
    expect(
      errors([
        Ability(Trigger.deploy, [draw], branch: Branch.fallback),
      ]),
      contains('advanced.fallback'),
    );
    expect(
      errors([
        Ability(Trigger.deploy, [const Effect(EffectType.mark)]),
      ]),
      contains('advanced.mark'),
    );
    expect(
      errors([
        Ability(Trigger.deploy, [
          draw,
        ], condition: const Check(Predicate.marks)),
      ]),
      contains('advanced.name'),
    );
    expect(
      errors([
        choices.first,
        choices.last.copyWith(
          effects: [
            const Effect(EffectType.damage, selector: Selector(Target.manual)),
          ],
        ),
      ]),
      contains('advanced.branch'),
    );
    expect(errors(AdvancedRules.accumulate('粮食', Trigger.turnStart)), isEmpty);
  });
}
