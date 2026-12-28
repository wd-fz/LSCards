import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/rule_lab.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:test/test.dart';

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final fresh = base.newMod(
    const ModProfile(id: 'survey', title: '前哨观察'),
    const FactionProfile(
      id: 'buoy',
      title: '浮标',
      color: 0x328983,
      headquarters: '灯塔',
    ),
    template: 'tide',
  );
  final blank = CardDraft.newUnit(fresh, '灯塔守卫').apply(fresh, '');
  RuleLab lab(
    List<Ability> rules, {
    TrialSetup setup = const TrialSetup(),
    CardKind kind = CardKind.infantry,
  }) {
    final model = CardDraft.newUnit(blank, '观察员').kind(kind);
    final draft = model.copyWith(
      card: model.card.copyWith(cost: 1, abilities: rules),
    );
    final source = draft.apply(blank, '');
    return RuleLab(trialBoard(source, draft.card.id, base, setup: setup));
  }

  test('试算的条件、公式、目标与正局一致，撤回同时还原牌库、计数和随机数', () {
    final trial = lab(
      [
        Ability(Trigger.deploy, const [
          Effect(EffectType.mark, key: '观测'),
          Effect(
            EffectType.damage,
            selector: Selector(Target.randomEnemy),
            amountFrom: Formula(
              Metric.marks,
              key: '观测',
              factor: 2,
              divisor: 3,
              offset: 1,
            ),
          ),
        ], condition: const Check(Predicate.marks, key: '观测', value: 2)),
        Ability(Trigger.deploy, const [
          Effect(EffectType.draw),
        ], condition: const Check(Predicate.frontline)),
      ],
      setup: const TrialSetup(
        marks: {'观测': 3},
        credits: 18,
        capacity: 7,
        theirHp: 28,
        seed: 932,
      ),
    );
    final s = trial.state;
    final action = trial.choices.first.first;
    final real = trial.engine.apply(s, Side.a, action);
    final t = trial.perform(action);
    expect(t.result.accepted, isTrue);
    expect(t.result.state.hash, real.state.hash);
    expect(
      t.result.events.map((e) => e.toJson()),
      real.events.map((e) => e.toJson()),
    );
    expect(t.result.state.rng, isNot(s.rng));
    expect(trial.state.a.credits, 17);
    expect(trial.state.a.capacity, 7);
    expect(trial.state.piece(2)!.health, 28);
    expect(trial.state.a.marks('观测'), 4);
    expect(t.trace.map((r) => r.stage), [
      RuleStage.checked,
      RuleStage.resolved,
      RuleStage.measured,
      RuleStage.resolved,
      RuleStage.checked,
      RuleStage.condition,
    ]);
    final calc = t.trace[2];
    expect([calc.input, calc.value, calc.ability, calc.step], [4, 3, 1, 2]);
    final victim = t.trace[3].targets.single;
    expect(s.piece(victim.uid)!.cardId, victim.card);
    expect(t.trace[4].passed, isFalse);
    trial.undo();
    expect(trial.canRedo, isTrue);
    expect(trial.state.hash, s.hash);
    trial.redo();
    expect(trial.last, same(t));
    expect(trial.state.hash, real.state.hash);
    expect(trial.canRedo, isFalse);
    trial.undo();
    expect(trial.perform(action).result.state.hash, real.state.hash);
    expect(trial.last!.trace[3].targets.single, victim);
    expect(trial.canRedo, isFalse);
    expect(trial.perform(const Play(500)).result.accepted, isFalse);
    expect(trial.state.hash, real.state.hash);
    trial.undo();
    expect(trial.last!.result.accepted, isTrue);
    trial.reset();
    expect(trial.canUndo, isFalse);
    expect(trial.canRedo, isFalse);
    expect(trial.state.hash, s.hash);
    expect(trialMarks(trial.pack.rules[s.a.hand.first]), {'观测'});
  });

  test('设定双方的阵亡与同名计数，撤回后选择另一条路线会替换重做历史', () {
    final trial = lab(
      [
        Ability(
          Trigger.deploy,
          const [
            Effect(
              EffectType.damage,
              selector: Selector(Target.enemyHq),
              amountFrom: Formula(
                Metric.marks,
                key: '航标',
                side: Allegiance.enemy,
              ),
            ),
          ],
          skill: '追迹',
          condition: const Check(
            Predicate.measure,
            measure: Formula(Metric.casualties, side: Allegiance.enemy),
            value: 3,
          ),
        ),
      ],
      setup: const TrialSetup(
        theirMarks: {'航标': 5},
        marks: {'航标': 1},
        casualties: 1,
        theirCasualties: 3,
        theirHp: 28,
      ),
    );
    final original = trial.state;
    expect(original.b.lastLoss, original.piece(3)!.cardId);
    expect(original.a.count('casualties'), 1);
    expect(original.piece(2)!.maxHealth, 28);
    final action = trial.choices.first.first;
    final step = trial.perform(action);
    expect(step.trace.every((entry) => entry.skill == '追迹'), isTrue);
    expect(trial.state.piece(2)!.health, 23);
    expect(trial.state.a.marks('航标'), 1);
    expect(trial.state.b.marks('航标'), 5);
    trial.undo();
    trial.perform(const EndTurn());
    expect(trial.state.active, Side.b);
    expect(trial.canRedo, isFalse);
    trial.redo();
    expect(trial.state.piece(2)!.health, 28);
    trial.reset();
    expect(trial.state, same(original));
  });

  test('试算场面可加入特定搭档和对手起手牌，陪练靶不混入开发候选', () {
    final own = blank.rules.cards.values.firstWhere((c) => c.kind.isUnit);
    final ally = own.id;
    final trial = lab(
      [
        Ability(Trigger.deploy, const [
          Effect(
            EffectType.discover,
            amount: 3,
            match: CardFilter(family: Family.unit),
          ),
        ]),
      ],
      kind: CardKind.order,
      setup: TrialSetup(
        empty: true,
        front: null,
        support: ally,
        enemy: ally,
        sparringCard: ally,
        copies: 4,
        casualties: 3,
        credits: 40,
        capacity: 0,
      ),
    );
    final s = trial.state;
    expect(s.a.credits, creditLimit);
    expect(s.a.capacity, 0);
    expect(s.a.lastLoss, ally);
    expect(s.a.count('casualties'), 3);
    expect(s.a.hand.length, 5);
    expect(s.b.hand.first, ally);
    expect(s.front, isNull);
    expect(s.pieces.map((p) => p.uid), [1, 2, 3, 7]);
    expect(s.piece(3)!.cardId, ally);
    expect(s.piece(7)!.health, own.health);
    expect(
      trial.pack.rules.cards.values
          .where((c) => c.id.startsWith('trial.'))
          .any((c) => c.collectible),
      isFalse,
    );
    final plays = trial.choices.first.cast<Play>();
    expect(plays, isNotEmpty);
    for (final play in plays) {
      expect(blank.rules.cards.containsKey(play.option), isTrue);
      final t = trial.perform(play);
      expect(t.result.accepted, isTrue);
      expect(t.result.state.a.hand, contains(play.option));
      trial.undo();
    }
  });

  test('开发条件没有匹配时仍能合法打出，不得凭空生成陪练牌', () {
    final trial = lab([
      Ability(Trigger.deploy, const [
        Effect(
          EffectType.discover,
          amount: 3,
          match: CardFilter(family: Family.unit, minCost: 24),
        ),
        Effect(EffectType.mark, key: '检查'),
      ]),
    ], kind: CardKind.order);
    final play = trial.choices.first.single as Play;
    expect(play.option, isNull);
    final hand = trial.state.a.hand;
    final result = trial.perform(play).result;
    expect(result.accepted, isTrue);
    expect(result.state.a.hand, hand.skip(1));
    expect(result.state.a.marks('检查'), 1);
  });

  test('回合限次只影响当前回合，传入的计数先判断再加，不激活战役代码', () {
    final trial = lab(
      [
        Ability(Trigger.deploy, const [
          Effect(EffectType.mark, key: '编队'),
        ], limit: RepeatLimit.perCard),
      ],
      setup: const TrialSetup(copies: 3),
      kind: CardKind.order,
    );
    trial.perform(const Play(0));
    final limited = trial.perform(const Play(1));
    expect(trial.state.a.marks('编队'), 1);
    expect(limited.trace.single.stage, RuleStage.limited);
    trial.perform(const EndTurn());
    trial.perform(const EndTurn());
    trial.perform(const Play(1));
    expect(trial.state.a.marks('编队'), 2);
    expect(trial.state.a.campaign.containsKey('ownTurns'), isFalse);
  });

  test('连锁熔断保留本地诊断并整体撤销，正式事件没有诊断信息', () {
    final trial = lab([
      Ability(Trigger.deploy, const [
        Effect(EffectType.mark, key: '启动'),
        Effect(EffectType.reinforce, origin: CopySource.self),
      ]),
    ]);
    final before = trial.state;
    final action = trial.choices.first.first;
    final debug = <RuleTrace>[];
    final small = GameEngine(trial.pack.rules, maxSteps: 6);
    final t = small.apply(before, Side.a, action, trialTrace: debug);
    expect(debug, isNotEmpty);
    expect(t.accepted, isFalse);
    expect(t.events.single.type, EventType.error);
    expect(t.state.hash, before.hash);
    expect(t.state.a.marks('启动'), 0);
    expect(
      small.apply(before, Side.a, action).events.single.toJson(),
      t.events.single.toJson(),
    );
  });
}
