import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  const intel = Effect(EffectType.intel, amount: 2);
  const control = Effect(EffectType.control, selector: manual);
  const area = Effect(
    EffectType.damage,
    selector: Selector(Target.allEnemies),
    amount: 2,
  );
  final g = engine([
    spell('intercept', [intel]),
    spell('sweep', [area]),
    spell('take', [control]),
    spell('recall', [const Effect(EffectType.recall, selector: manual)]),
    spell('fallBack', [const Effect(EffectType.retreat, selector: manual)]),
    spell('selfHelp', [
      const Effect(
        EffectType.heal,
        selector: Selector(Target.manual, side: Allegiance.ally),
      ),
    ]),
    card(
      'ambusher',
      CardKind.infantry,
      power: 5,
      traits: [Trait.covert, Trait.ambush],
    ),
    card('scout', CardKind.tank, traits: [Trait.covert, Trait.blitz]),
    card('screen', CardKind.fighter, traits: [Trait.covert, Trait.guard]),
    card('joint', CardKind.infantry, traits: [Trait.cooperation]),
    card(
      'radio',
      CardKind.infantry,
      abilities: [
        Ability(Trigger.deploy, [area]),
      ],
    ),
    card(
      'reverse',
      CardKind.counter,
      abilities: [
        Ability(Trigger.enemyAttack, [
          const Effect(EffectType.control, selector: Selector(Target.source)),
        ]),
      ],
    ),
    spell('plan', [ping]).copyWith(traits: [Trait.cooperation]),
  ]);
  Transition go(MatchState s, GameAction a) => act(s, a, game: g);
  Piece at(
    int uid,
    String id,
    int slot, {
    Side side = Side.b,
    bool front = false,
  }) => unit(uid, side, id, slot, game: g, front: front);
  MatchState reload(MatchState s) {
    final copy = MatchState.fromJson(s.toJson());
    expect(copy.hash, s.hash);
    return copy;
  }

  group('情报', () {
    test('只抽未明牌的手牌，不泄漏牌库或反制，多次触发不会重复或空转随机数', () {
      final first = arena(
        hqSlot: 0,
        hand: ['intercept', 'intercept', 'intercept'],
        enemyHand: ['foot', 'trap', 'fog'],
        secrets: ['counter'],
      );
      final play = go(first, const Play(0));
      expect(play.state.hash, go(first, const Play(0)).state.hash);
      final a = g.view(play.state, Side.a), b = g.view(play.state, Side.b);
      expect(a.opponent.revealed, hasLength(2));
      expect(b.me.revealed, a.opponent.revealed);
      expect(a.me.revealed, isEmpty);
      for (final e in a.opponent.revealed.entries) {
        expect(e.value, b.hand[e.key]);
      }
      expect(() => a.opponent.revealed[2] = 'test', throwsUnsupportedError);
      final log = play.events.where((e) => e.type == EventType.intel).single;
      expect(log.cardId, isNull);
      expect(log.value, 2);
      final next = go(reload(play.state), const Play(0));
      expect(
        next.events.where((e) => e.type == EventType.intel).single.value,
        1,
      );
      expect(g.view(next.state, Side.a).opponent.revealed, {
        0: 'foot',
        1: 'trap',
        2: 'fog',
      });
      final last = go(next.state, const Play(0));
      expect(last.state.rng, next.state.rng);
      expect(last.events.where((e) => e.type == EventType.intel), isEmpty);
    });
    test('多张明牌转入反制区后，仅触发的牌离开公开手牌，其他位置保持顺序', () {
      const ids = ['a', 'b', 'c', 'd', 'e'];
      for (final first in ids) {
        for (final second in ids.where((id) => id != first)) {
          var p = Commander(
            faction: 'tide',
            hand: ids,
            revealed: [0, 1, 2, 3, 4],
          );
          for (final name in [first, second]) {
            final index = p.hand.indexOf(name);
            p = p.withoutCard(index).armFrom(p, index);
            expect(p.publicIntel, ids.asMap());
            p = p.copyWith(hand: [...p.hand, 'draw']);
            expect(p.publicIntel, ids.asMap());
          }
          p = p.disarm(0, 5);
          expect(p.publicIntel, ids.asMap());
          p = p.revealCounter(0);
          expect(
            p.publicIntel,
            ids.where((id) => id != second).toList().asMap(),
          );
          expect(p.handSize, 6);
        }
      }
    });

    test('同名牌分别标记。激活和自动解除不移动公开位置，抽牌不继承标记', () {
      final start = arena(
        hqSlot: 0,
        hand: ['foot', 'foot', 'counter', 'shield'],
      );
      var s = start.copyWith(a: start.a.copyWith(revealed: {1, 2, 3}));
      s = go(s, const Play(0, slot: 0)).state;
      expect(g.view(s, Side.b).opponent.revealed, {
        0: 'foot',
        1: 'counter',
        2: 'shield',
      });
      final seen = g.view(s, Side.b).opponent.revealed;
      s = go(s, const Play(1)).state;
      expect(g.view(s, Side.b).opponent.revealed, seen);
      expect(s.a.secrets, ['counter']);
      expect(g.apply(s, Side.a, const Disarm(0)).accepted, isFalse);
      expect(g.view(s, Side.b).opponent.revealed, seen);
      s = go(go(s, const EndTurn()).state, const EndTurn()).state;
      expect(g.view(s, Side.b).opponent.revealed, seen);
      expect(s.a.hand.last, 'foot');
      expect(s.a.hand, hasLength(4));
    });
  });

  group('隐蔽', () {
    test('敌方看不到卡名、阵营、数值与其他词条，推进不揭示，攻击前翻面', () {
      final drop = go(
        arena(hqSlot: 0, hand: ['scout'], pieces: [at(3, 'foot', 1)]),
        const Play(0, slot: 0),
      );
      expect(
        drop.events.singleWhere((e) => e.type == EventType.deploy).cardId,
        isNull,
      );
      final march = go(drop.state, const Advance(20, 0));
      final s = reload(march.state);
      final hidden = g.view(s, Side.b).piece(20)!;
      expect(hidden.cardId, Piece.hiddenId);
      expect(hidden.traits, {Trait.covert});
      expect((hidden.attack, hidden.health, hidden.maxHealth), (0, 0, 0));
      expect(hidden.lane, Lane.front);
      expect(g.view(s, Side.a).piece(20)!.cardId, 'scout');
      final fight = go(s, const Attack(20, 3));
      expect(
        fight.events.singleWhere((e) => e.type == EventType.unmask).cardId,
        'scout',
      );
      expect(g.view(fight.state, Side.b).piece(20)!.masked, isFalse);
    });
    test('无论敌我或范围，指令不能命中隐蔽。单位能力可以', () {
      final s = arena(
        hqSlot: 0,
        hand: ['strike', 'take', 'selfHelp', 'sweep', 'radio'],
        pieces: [
          at(3, 'ambusher', 1),
          at(4, 'scout', 1, side: Side.a),
          at(5, 'foot', 2),
        ],
      );
      for (final i in [0, 1, 2]) {
        expect(
          g.apply(s, Side.a, Play(i, target: i == 2 ? 4 : 3)).accepted,
          isFalse,
        );
      }
      final sweep = go(s, const Play(3)).state;
      expect(sweep.piece(3)!.health, 4);
      expect(sweep.piece(5)!.health, 2);
      final deploy = go(sweep, const Play(3, slot: 0)).state;
      expect(deploy.piece(3)!.health, 2);
      expect(deploy.piece(5), isNull);
    });
    test('翻面事件只在公开时包含该时点的真实攻防，不复原已有伤势', () {
      final enemy = at(3, 'ambusher', 1).copyWith(attack: 1, health: 2);
      final s = arena(
        hqSlot: 0,
        pieces: [
          enemy,
          at(4, 'foot', 0, side: Side.a, front: true),
        ],
      );
      expect(g.view(s, Side.a).piece(3)!.health, 0);
      final shot = go(s, const Attack(4, 3));
      final e = shot.events.singleWhere((ev) => ev.type == EventType.unmask);
      final restored = GameEvent.fromJson(e.toJson()).exposed!;
      expect((restored.attack, restored.health, restored.maxHealth), (1, 2, 4));
      expect(restored.has(Trait.covert), isFalse);
      expect(
        shot.events
            .where((ev) => ev.type != EventType.unmask)
            .every((ev) => ev.exposed == null),
        isTrue,
      );
    });
    test('被攻击先翻牌再伏击。对手预览和陪练看不到隐藏反击', () {
      const attack = Attack(4, 3);
      final s = arena(
        hqSlot: 0,
        pieces: [
          at(3, 'ambusher', 1),
          at(4, 'foot', 0, side: Side.a, front: true),
        ],
      );
      final view = g.view(s, Side.a);
      expect(estimateFire(g.rules, view, attack), (
        taken: 0,
        dealt: 0,
        conditional: true,
      ));
      final alt = s.copyWith(
        pieces: [...s.pieces.where((p) => p.uid != 3), at(3, 'screen', 1)],
      );
      final v2 = g.view(alt, Side.a);
      expect(view.piece(3)!.toJson(), v2.piece(3)!.toJson());
      expect(
        view.legal.map((m) => m.toJson()),
        v2.legal.map((m) => m.toJson()),
      );
      for (final level in Difficulty.values) {
        final bot = Opponent(g.rules, level: level);
        expect(bot.choose(view).toJson(), bot.choose(v2).toJson());
      }
      final shot = go(s, attack);
      expect(shot.state.piece(4), isNull);
      expect(shot.state.piece(3)!.health, 4);
      expect(shot.state.piece(3)!.has(Trait.covert), isFalse);
      final events = shot.events.map((x) => x.type).toList();
      expect(
        events.indexOf(EventType.unmask),
        lessThan(events.indexOf(EventType.retaliate)),
      );
    });
    test('隐蔽战斗机不以守护或拦截泄漏身份，取消攻击也不重新隐蔽', () {
      final s = arena(
        hqSlot: 0,
        pieces: [
          at(3, 'screen', 1),
          at(4, 'bomb', 1, side: Side.a),
          at(5, 'plane', 2, side: Side.a),
        ],
        secrets: ['counter'],
      );
      final choices = g.view(s, Side.a).legal.whereType<Attack>();
      expect(choices.where((a) => a.target == 2), hasLength(2));
      final shot = go(s, const Attack(5, 3));
      expect(shot.state.piece(3)!.has(Trait.covert), isFalse);
      expect(shot.state.piece(3)!.health, 4);
      expect(
        shot.events.map((e) => e.type),
        containsAllInOrder([
          EventType.unmask,
          EventType.reveal,
          EventType.cancel,
        ]),
      );
      expect(
        g
            .view(shot.state, Side.a)
            .legal
            .whereType<Attack>()
            .any((a) => a.target == 2),
        isFalse,
      );
    });
  });
  group('控制', () {
    test('前线独守转交整条前线，立即可指挥，身份、伤势、原持有者保留', () {
      final p = at(
        3,
        'foot',
        0,
        front: true,
      ).copyWith(health: 2, moved: true, attacks: 1);
      final full = [
        for (var i = 0; i < 4; i++) at(4 + i, 'foot', i + 1, side: Side.a),
      ];
      final start = arena(hqSlot: 0, hand: ['take'], pieces: [p, ...full]);
      final result = go(start, const Play(0, target: 3));
      final state = reload(result.state);
      final changed = state.piece(3)!;
      expect(
        (changed.owner, changed.origin, changed.lane, changed.health),
        (Side.a, Side.b, Lane.front, 2),
      );
      expect(state.front, Side.a);
      expect(
        result.events.map((e) => e.type),
        containsAllInOrder([EventType.control, EventType.capture]),
      );
      expect(go(state, const Attack(3, 2)).state.piece(2)!.health, 6);
      final two = start.copyWith(
        pieces: [...start.pieces, at(12, 'foot', 1, front: true)],
      );
      expect(g.apply(two, Side.a, const Play(0, target: 3)).accepted, isFalse);
      expect(
        g.apply(start, Side.a, const Play(0, target: 2)).accepted,
        isFalse,
      );
    });
    test('前线有同伴时转去新控制者支援线。钳击拆除，撤回原持有者手牌', () {
      final a = at(3, 'foot', 0, front: true).withLink(4, 2);
      final b = at(4, 'tank', 1, front: true).withLink(3, 2);
      final s = arena(
        hqSlot: 0,
        hand: ['take'],
        pieces: [a, b],
        enemyHand: ['recall'],
      );
      final r = go(s, const Play(0, target: 3));
      expect(r.state.front, Side.b);
      expect(r.state.piece(3)!.lane, Lane.support);
      expect(r.state.piece(4)!.slot, 0);
      expect(r.state.piece(3)!.links, isEmpty);
      expect(r.state.piece(4)!.links, isEmpty);
      expect(r.state.piece(4)!.attack, 3);
      final next = go(r.state, const EndTurn()).state;
      final back = go(next, const Play(0, target: 3)).state;
      expect(back.a.hand, isEmpty);
      expect(back.b.hand, contains('foot'));
      expect(back.piece(3), isNull);
    });
    test('原持有者手满，撤退产生的溢出和被消灭单位均进原弃牌区', () {
      final taken = at(3, 'foot', 1).copyWith(owner: Side.a);
      final full = arena(
        hqSlot: 0,
        pieces: [taken],
        enemyHand: List.filled(9, 'foot'),
      );
      final state = full.copyWith(
        active: Side.b,
        b: full.b.copyWith(hand: ['fallBack', ...List.filled(8, 'shield')]),
      );
      final retreat = go(state, const Play(0, target: 3));
      expect(retreat.state.b.hand, hasLength(9));
      expect(retreat.state.b.hand.last, 'foot');
      final own = full.copyWith(a: full.a.copyWith(hand: ['toPort']));
      final recall = engine([
        spell('toPort', [
          const Effect(
            EffectType.recall,
            selector: Selector(Target.manual, side: Allegiance.ally),
          ),
        ]),
      ]);
      final over = act(own, const Play(0, target: 3), game: recall);
      expect(over.state.b.discard, ['foot']);
      expect(over.state.a.discard, ['toPort']);
      expect(over.events.last.type, EventType.overdraw);
      final wounded = state.copyWith(
        b: state.b.copyWith(hand: ['strike']),
        pieces: [
          ...state.pieces.where((p) => p.uid != 3),
          taken.copyWith(health: 2),
        ],
      );
      final dead = go(wounded, const Play(0, target: 3)).state;
      expect(dead.b.discard, ['strike', 'foot']);
      expect(dead.a.discard, isEmpty);
    });
    test('反制夺取攻击者后原攻击停止，不会打到新队友', () {
      final s = arena(
        hqSlot: 0,
        pieces: [at(3, 'foot', 0, side: Side.a, front: true)],
        secrets: ['reverse'],
      );
      final r = go(s, const Attack(3, 2));
      expect(r.state.piece(3)!.owner, Side.b);
      expect(r.state.piece(2)!.health, 9);
      expect(r.events.map((e) => e.type), isNot(contains(EventType.attack)));
    });
  });

  group('协力和士气', () {
    test('本回合新部署的单位不作支援，士气伤害逐次加一，过回合后满足条件', () {
      var s = arena(hqSlot: 0, hand: ['foot', 'joint', 'plan', 'joint']);
      s = go(s, const Play(0, slot: 1)).state;
      expect(g.view(s, Side.a).moraleCost(g.rules['joint']), 1);
      final first = go(s, const Play(0, slot: 1));
      expect(first.state.piece(1)!.health, 8);
      expect(g.view(first.state, Side.a).moraleCost(g.rules['plan']), 2);
      s = go(first.state, const Play(0)).state;
      expect((s.a.morale, s.piece(1)!.health), (2, 6));
      expect(s.piece(2)!.health, 8);
      s = reload(go(go(s, const EndTurn()).state, const EndTurn()).state);
      expect(g.view(s, Side.a).moraleCost(g.rules['joint']), 0);
      s = go(s, const Play(0, slot: 1)).state;
      expect((s.a.morale, s.piece(1)!.health), (2, 6));
      expect(g.view(s, Side.b).opponent.morale, 2);
    });
    test('回合开始后友军离场仍满足，只有总部则不满足', () {
      final s = arena(
        hqSlot: 0,
        hand: ['joint'],
        pieces: [at(3, 'foot', 1, side: Side.a)],
      );
      final snapshot = go(go(s, const EndTurn()).state, const EndTurn()).state;
      final left = snapshot.copyWith(
        pieces: snapshot.pieces.where((p) => p.uid != 3),
      );
      expect(g.view(reload(left), Side.a).moraleCost(g.rules['joint']), 0);
      final next = go(go(left, const EndTurn()).state, const EndTurn()).state;
      expect(g.view(next, Side.a).moraleCost(g.rules['joint']), 1);
    });
    test('士气致命时停止部署。人机拒绝主动打出会摧毁己方总部的牌', () {
      final s = arena(hqSlot: 0, hand: ['joint']);
      final low = s.copyWith(
        pieces: [s.piece(1)!.copyWith(health: 1), s.piece(2)!],
      );
      for (final level in Difficulty.values) {
        expect(
          Opponent(g.rules, level: level).choose(g.view(low, Side.a)),
          isA<EndTurn>(),
        );
      }
      final r = go(low, const Play(0, slot: 0));
      expect(r.state.winner, Side.b);
      expect(r.events.map((e) => e.type), isNot(contains(EventType.deploy)));
    });
    test('无协力牌的旧式对局不追加状态字段', () {
      final s = arena(hqSlot: 0, pieces: [at(3, 'foot', 1, side: Side.a)]);
      final next = go(go(s, const EndTurn()).state, const EndTurn()).state;
      expect(next.a.toJson().keys, isNot(contains('formation')));
      expect(next.a.toJson().keys, isNot(contains('revealed')));
      expect(next.a.toJson().keys, isNot(contains('morale')));
      expect(next.piece(3)!.toJson().keys, isNot(contains('origin')));
    });
  });

  test('体检拒绝情报越界、控制总部、隐蔽烟幕和错误协力词条', () {
    final p = g.rules['foot'];
    void check(CardDef c, String code) {
      expect(
        const CardLinter().inspect(c, g.rules).map((i) => i.code),
        contains(code),
      );
    }

    check(spell('wrong', [intel, intel]), 'intel.invalid');
    check(
      p.copyWith(
        abilities: [
          Ability(Trigger.deploy, [intel]),
          Ability(Trigger.death, [intel]),
        ],
      ),
      'intel.invalid',
    );
    check(
      p.copyWith(
        abilities: [
          Ability(
            Trigger.deploy,
            [intel],
            condition: const Check(Predicate.knownCards, value: handLimit + 1),
          ),
        ],
      ),
      'knownCards.range',
    );
    check(
      spell('wrong', [const Effect(EffectType.intel, amount: 4)]),
      'intel.invalid',
    );
    check(
      spell('wrong', [
        const Effect(EffectType.control, selector: Selector(Target.enemyHq)),
      ]),
      'control.invalid',
    );
    check(p.copyWith(traits: [Trait.smoke, Trait.covert]), 'covert.invalid');
    check(
      p.copyWith(token: true, traits: [Trait.cooperation]),
      'cooperation.invalid',
    );
  });
}
