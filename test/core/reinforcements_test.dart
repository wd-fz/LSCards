import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final g = engine(pack.rules.cards.values.toList());
  Transition go(MatchState s, GameAction a) => act(s, a, game: g);
  Piece troop(String id, {Side side = Side.a, int slot = 0}) =>
      unit(3, side, id, slot, game: g);
  bool converts(CardDef c) => c.abilities
      .expand((a) => a.effects)
      .any((e) => e.type == EffectType.convert);

  test('十个阵营各两张可组转换牌，专属盟国无精英，所有新牌进入联合预组', () {
    final additions = pack.rules.cards.values
        .where(
          (c) =>
              pack.beforeSupport!.rules.cards.containsKey(c.id) &&
              !pack.beforeReinforcements!.rules.cards.containsKey(c.id),
        )
        .toList();
    expect(additions, hasLength(16));
    expect(additions.singleWhere((c) => !c.collectible).id, 'neutral.launch');
    final decks = presets(pack, strict: true);
    for (final f in pack.beforeManuscript!.rules.factions.values) {
      final pool = pack.rules.cards.values.where(
        (c) => c.collectible && c.faction == f.id && converts(c),
      );
      expect(pool, hasLength(2), reason: f.id);
      if (f.allyOnly) {
        expect(pool.any((c) => c.rarity == Rarity.elite), false);
        expect(additions, containsAll(pool));
      }
      expect(decks.expand((d) => d.cards), containsAll(pool.map((c) => c.id)));
    }
  });

  test('25 张牌首次占领和加入友军前线各生效一次，既有前线单位不重复触发', () {
    final cards = pack.rules.cards.values.where(
      (c) => c.abilities.any((a) => a.trigger == Trigger.enterFront),
    );
    expect(cards, hasLength(25));
    expect(
      pack.rules.cards.values
          .expand((c) => c.abilities)
          .any((a) => a.trigger == Trigger.capture),
      false,
    );
    for (final c in cards) {
      expect(pack.lookup('text.${c.id}'), contains('进入前线时'), reason: c.id);
      final ability = c.abilities.singleWhere(
        (a) => a.trigger == Trigger.enterFront,
      );
      for (final reinforcement in [false, true]) {
        final s = arena(
          enemyHand: ['foot'],
          pieces: [
            troop(c.id),
            if (reinforcement)
              unit(4, Side.a, 'tide.otter', 0, game: g, front: true),
            unit(5, Side.b, 'foot', 0),
          ],
        );
        final t = go(
          s.copyWith(a: s.a.copyWith(credits: 4)),
          const Advance(3, 0),
        );
        final context = '${c.id} reinforcement=$reinforcement';
        expect(
          t.events.where((e) => e.type == EventType.capture),
          hasLength(reinforcement ? 0 : 1),
          reason: context,
        );
        if (reinforcement) {
          expect(t.state.piece(4)!.attack, s.piece(4)!.attack, reason: context);
        }
        for (final e in ability.effects) {
          final event = switch (e.type) {
            EffectType.credits => EventType.credits,
            EffectType.destroyCapacity ||
            EffectType.capacity ||
            EffectType.filledCapacity => EventType.capacity,
            EffectType.draw => EventType.draw,
            EffectType.grant => EventType.trait,
            EffectType.intel => EventType.intel,
            EffectType.damage => EventType.damage,
            EffectType.buff => EventType.buff,
            EffectType.summon => EventType.deploy,
            EffectType.convert => EventType.convert,
            EffectType.promote => EventType.promote,
            _ => throw StateError('Unverified entry effect ${e.type}'),
          };
          expect(
            t.events.where(
              (x) =>
                  x.type == event &&
                  (event != EventType.credits || (x.value ?? 0) > 0),
            ),
            hasLength(1),
            reason: context,
          );
        }
      }
    }
  });

  test('抑制阻止进线效果，旧牌表仍要求首次占领', () {
    final old = pack.beforeReinforcements!;
    final previous = engine(old.rules.cards.values.toList());
    final mover = troop('tide.scout');
    final s = arena(pieces: [mover, unit(4, Side.a, 'tank', 0, front: true)]);
    expect(go(s, const Advance(3, 1)).state.a.hand, ['foot']);
    expect(act(s, const Advance(3, 1), game: previous).state.a.hand, isEmpty);
    expect(old.lookup('text.tide.scout'), contains('夺取前线时'));
    final suppressed = mover.suppress(pack.rules['tide.scout']);
    final blocked = arena(
      pieces: [suppressed, unit(4, Side.a, 'tank', 0, front: true)],
    );
    expect(go(blocked, const Advance(3, 1)).state.a.hand, isEmpty);
  });

  test('浮渡改装和冰面崩解分别只接收友军步兵与敌军坦克', () {
    final s = arena(
      hand: ['reef.dockyard', 'frost.thaw'],
      pieces: [
        unit(3, Side.a, 'foot', 0),
        unit(4, Side.a, 'tank', 1),
        unit(5, Side.b, 'foot', 0),
        unit(6, Side.b, 'tank', 1),
      ],
    );
    for (final (index, uid, id) in [
      (0, 3, 'reef.crab'),
      (1, 6, 'neutral.straggler'),
    ]) {
      final plays = g
          .view(s, Side.a)
          .legal
          .whereType<Play>()
          .where((a) => a.index == index);
      expect(plays.single.target, uid);
      expect(go(s, plays.single).state.piece(uid)!.cardId, id);
    }
  });

  test('水机联络员选择手牌，装甲流水线只改两张并按顺序抽入', () {
    final s = arena(
      hand: ['foot', 'reef.deckhand', 'tank', 'forge.refit'],
      deck: ['foot', 'plane', 'tank'],
    );
    final deployed = go(s, const Play(1, slot: 0, handTarget: 2));
    expect(deployed.state.a.hand, ['foot', 'reef.skua', 'forge.refit']);
    expect(deployed.state.piece(20)!.cardId, 'reef.deckhand');
    final draw = go(deployed.state, const Play(2));
    expect(draw.state.a.hand, [
      'foot',
      'reef.skua',
      'forge.gray',
      'forge.gray',
    ]);
    expect(draw.state.a.deck, ['tank']);
    final event = draw.events.singleWhere((e) => e.type == EventType.convert);
    expect(
      (event.code, event.value, event.cardId, event.slot),
      ('deck', 2, null, null),
    );
  });

  test('随军铆工夺线保留已移动状态，雪原领队在新回合追加一张滑雪队', () {
    final s = arena(
      pieces: [
        troop('forge.rivet'),
        unit(4, Side.a, 'frost.muster', 1, game: g),
      ],
    );
    final front = go(s, const Advance(3, 0)).state;
    final tank = front.piece(3)!;
    expect(
      (tank.cardId, tank.lane, tank.moved),
      ('forge.steel', Lane.front, true),
    );
    final back = go(go(front, const EndTurn()).state, const EndTurn()).state;
    expect(back.a.hand, ['foot', 'frost.patrol']);
  });

  test('假炮阵地激活不公开，触发才转换攻击者并取消攻击', () {
    final armed = go(
      arena(hand: ['dusk.decoy'], pieces: [unit(3, Side.b, 'gun', 0)]),
      const Play(0),
    );
    expect(
      armed.events.any(
        (e) => e.type == EventType.convert || e.type == EventType.reveal,
      ),
      false,
    );
    expect(armed.state.a.secrets, ['dusk.decoy']);
    final start = go(armed.state, const EndTurn()).state;
    final t = go(start, const Attack(3, 1));
    expect(t.state.a.secrets, isEmpty);
    expect(t.state.piece(1)!.health, start.piece(1)!.health);
    expect(t.state.piece(3)!.cardId, 'neutral.straggler');
    expect(t.state.piece(3)!.attacks, 1);
    expect(
      t.events.map((e) => e.type),
      containsAllInOrder([
        EventType.reveal,
        EventType.convert,
        EventType.cancel,
      ]),
    );
  });

  test('密函调包与沙海抢修员分开结算，转换事件不带手牌标识或下标', () {
    final s = arena(
      hand: ['dusk.veil', 'strike'],
      enemyHand: ['foot', 'gun'],
      secrets: ['counter'],
      pieces: [troop('dune.salvage', side: Side.b)],
    );
    final swapped = go(s, const Play(0));
    expect(swapped.state.b.hand, contains('neutral.stock'));
    expect(swapped.state.b.revealed, hasLength(1));
    final dead = go(swapped.state, const Play(0, target: 3));
    expect(dead.state.b.hand, contains('dune.fuel'));
    expect(dead.state.b.secrets, ['counter']);
    for (final result in [swapped, dead]) {
      final e = result.events.singleWhere((e) => e.type == EventType.convert);
      expect((e.side, e.code, e.value), (Side.b, 'hand', 1));
      expect([
        e.cardId,
        e.source,
        e.slot,
        e.target,
        e.exposed,
      ], everyElement(isNull));
    }
  });

  test('飞越沙脊先转换再强化，紧急升空和炮班换装组只改变目标身份', () {
    final s = arena(
      hand: ['dune.overrun', 'tide.screen', 'ember.scuttle'],
      pieces: [unit(3, Side.a, 'foot', 0)],
    );
    final car = go(s, const Play(0, target: 3)).state.piece(3)!;
    expect((car.cardId, car.attack, car.health), ('dune.wisp', 4, 3));
    expect(car.has(Trait.shock), true);
    final wing = go(s, const Play(1, target: 3)).state.piece(3)!;
    expect((wing.cardId, wing.has(Trait.blitz)), ('neutral.launch', true));
    final battery = go(s, const Play(2, slot: 0, target: 3)).state;
    expect(battery.piece(3)!.cardId, 'ember.howitzer');
    expect(battery.piece(20)!.cardId, 'ember.scuttle');
  });

  test('归队车组只在非致命伤后换装，全员渡江不转换后来抽到的牌', () {
    for (final health in [2, 3]) {
      final s = arena(
        hand: ['tide.mine'],
        pieces: [troop('ridge.crew', side: Side.b).copyWith(health: health)],
      );
      final t = go(s, const Play(0, target: 3));
      expect(t.state.piece(3)?.cardId, health == 2 ? null : 'ridge.flame');
    }
    final cards = go(
      arena(hand: ['foot', 'river.muster', 'gun']),
      const Play(1),
    );
    expect(cards.state.a.hand, ['river.home', 'river.home', 'foot', 'gun']);
  });

  test('筑垒工兵插队时同时改造两名邻兵并加成，不影响总部', () {
    final s = arena(
      hand: ['pine.flares'],
      pieces: [unit(3, Side.a, 'foot', 0), unit(4, Side.a, 'tank', 1)],
    );
    final t = go(s, const Play(0, slot: 1));
    expect(
      t.events.where((e) => e.type == EventType.convert).map((e) => e.source),
      unorderedEquals([3, 4]),
    );
    for (final id in [3, 4]) {
      final guard = t.state.piece(id)!;
      expect((guard.cardId, guard.attack, guard.health), ('pine.warden', 2, 4));
    }
    expect(t.state.piece(1)!.health, s.piece(1)!.health);
  });
}
