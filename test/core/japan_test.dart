import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/state/card_effect.dart';
import 'package:test/test.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final rules = pack.rules;
  final engine = GameEngine(rules);
  const a = Side.a, b = Side.b;
  MatchState position(
    List<String> hand, {
    String own = 'china',
    String enemy = 'japan',
    List<String> other = const ['japan.haGo', 'japan.zero', 'japan.map'],
    List<String> secrets = const [],
    List<Piece> field = const [],
  }) => MatchState(
    a: Commander(
      faction: own,
      hand: hand,
      capacity: 10,
      credits: 10,
      deck: ['japan.scout'],
    ),
    b: Commander(
      faction: enemy,
      hand: other,
      credits: 8,
      capacity: 8,
      secrets: secrets,
    ),
    phase: Phase.battle,
    turn: 10,
    rng: 132,
    nextUid: 10,
    pieces: [
      Piece.deploy(1, a, rules['$own.hq'], 0),
      Piece.deploy(2, b, rules['$enemy.hq'], 0),
      ...field,
    ],
  );
  Transition play(MatchState s, GameAction move) {
    final t = engine.apply(s, a, move);
    expect(t.accepted, isTrue, reason: move.toJson().toString());
    expect(
      engine.apply(s, a, GameAction.fromJson(move.toJson())).state.hash,
      t.state.hash,
    );
    return t;
  }

  BattleCue cue(MatchState s, List<GameEvent> events, EventType type) {
    final i = events.indexWhere((e) => e.type == type);
    expect(i, greaterThanOrEqualTo(0));
    return BattleCue.visible(
      events[i],
      s.pieces,
      rules,
      a,
      following: events.skip(i + 1),
    );
  }

  test('东京、两套预组与 1.11 旧包分别可用', () {
    expect(rules.primary('japan').hq, 'japan.hq');
    expect(rules['japan.hq'].health, 20);
    final pool = rules.cards.values.where(
      (c) => c.faction == 'japan' && c.collectible,
    );
    expect(pool.where((c) => c.kind.isUnit), hasLength(26));
    expect(pool.where((c) => c.kind == CardKind.order), hasLength(15));
    expect(pool.where((c) => c.kind == CardKind.counter), hasLength(6));
    expect(
      presets(pack, strict: true).where((d) => d.faction == 'japan'),
      hasLength(2),
    );
    final previous = pack.beforeJapan!;
    expect(pack.rulesForLog(previous.rulesHash), same(previous));
    expect(previous.rules.cards, hasLength(557));
    expect(previous.rules['china.sabre'].maneuver, Maneuver.sabre);
    expect(previous.rules['china.yamamoto'].token, isTrue);
    final old = GameEngine(previous.rules);
    final s = position(['china.sabre'], enemy: 'tide', other: []);
    expect(old.apply(s, a, const Play(0, slot: 0)).accepted, isTrue);
    expect(
      old.apply(s, a, const Play(0, slot: 0, option: 'attack')).accepted,
      isFalse,
    );
  });

  test('大刀连三个合法选项，拒绝漏选和非法选项。手动选择不改变随机序列', () {
    final s = position(['china.sabre']);
    for (final o in [null, 'china.united', 'invalid']) {
      expect(engine.apply(s, a, Play(0, slot: 0, option: o)).accepted, isFalse);
    }
    for (final choice in SabreChoice.values) {
      final t = play(s, Play(0, slot: 0, option: choice.name));
      final u = t.state.piece(10)!;
      expect(u.has(Trait.guard), choice == SabreChoice.guard);
      expect(u.armor, choice == SabreChoice.armor ? 1 : 0);
      expect(u.attack, choice == SabreChoice.attack ? 5 : 2);
      expect(u.health, 7);
      expect(t.state.a.credits, 5);
      expect(t.state.rng, s.rng);
      final fx = CardEffect.of(cue(s, t.events, EventType.deploy), pack.name);
      expect(fx!.motif, Motif.blade);
      expect(fx.area, isFalse);
    }
  });

  test('前线通信兵只获得所选指令，未选择不部署', () {
    final s = position(['japan.liaison'], own: 'japan', enemy: 'china');
    expect(engine.apply(s, a, const Play(0, slot: 0)).accepted, isFalse);
    for (final id in ['japan.map', 'japan.smoke', 'japan.ammo']) {
      final t = play(s, Play(0, slot: 0, option: id));
      expect(t.state.a.hand, [id]);
      expect(t.events.any((e) => e.cardId == id), isFalse);
    }
  });
  test('伟大的抗日战争只对日本主国设为 8，长核落日圆按目标所属总部结算两次', () {
    for (final nation in ['japan', 'ridge']) {
      final japan = nation == 'japan';
      final s = position(['china.war'], enemy: nation);
      final t = play(s, const Play(0));
      expect(t.state.piece(1)!.health, 15);
      expect(t.state.piece(2)!.health, japan ? 8 : 15);
      final area = cue(s, t.events, EventType.order);
      expect(area.affected, {1, 2});
      expect(CardEffect.of(area, pack.name)!.area, isTrue);
      final s2 = position(['china.sunset'], enemy: nation);
      final result = play(s2, const Play(0, target: 2));
      expect(result.state.b.hand, hasLength(japan ? 1 : 2));
      expect(result.state.piece(2)!.health, japan ? 3 : 8);
      expect(
        result.events
            .where((e) => e.type == EventType.damage)
            .map((e) => e.value),
        japan ? [12, 5] : [12],
      );
      final self = play(s2, const Play(0, target: 1));
      expect(self.state.piece(1)!.health, 8);
      expect(self.state.b.hand, hasLength(2));
    }
  });
  test('碧蓝航线清空双方可见空军及山本五十六，地面部队保留', () {
    final s = position(
      ['china.azure', 'china.yamamoto'],
      other: ['china.yamamoto', 'japan.dawn'],
      field: [
        Piece.deploy(3, a, rules['china.tigers'], 1),
        Piece.deploy(4, b, rules['japan.dive'], 1),
        Piece.deploy(5, b, rules['japan.coast'], 2),
      ],
    );
    final t = play(s, const Play(0));
    expect(t.state.a.hand, isEmpty);
    expect(t.state.b.hand, ['japan.dawn']);
    expect(t.state.piece(5), isNotNull);
    for (final i in [3, 4]) {
      expect(t.state.piece(i), isNull);
    }
    final event = cue(s, t.events, EventType.order);
    // The dive bomber's death draw hits an empty pile. That subsequent
    // fatigue damage to Tokyo is not a flak target.
    expect(t.events.any((e) => e.type == EventType.fatigue), isTrue);
    expect(event.affected, {3, 4});
    expect(CardEffect.of(event, pack.name)!.motif, Motif.flak);
    expect(CardEffect.of(event, pack.name)!.area, isTrue);
  });
  test('炸断铁路桥只摧毁对手的槽位，面伤只命中敌方坦克', () {
    final s = position(
      ['japan.bridge'],
      own: 'japan',
      enemy: 'china',
      field: [
        Piece.deploy(3, a, rules['japan.haGo'], 1),
        Piece.deploy(4, b, rules['china.panzer'], 1),
        Piece.deploy(5, b, rules['china.sabre'], 2),
      ],
    );
    final t = play(s, const Play(0));
    expect(t.state.a.capacity, 10);
    expect(t.state.b.capacity, 7);
    expect(t.state.piece(3)!.health, 2);
    expect(t.state.piece(4)!.health, 3);
    expect(t.state.piece(5)!.health, 7);
  });
  test('山本五十六只增强友方空军并抽一张牌', () {
    final s = position(
      ['china.yamamoto'],
      own: 'japan',
      enemy: 'china',
      field: [
        Piece.deploy(3, a, rules['japan.ki27'], 1),
        Piece.deploy(4, b, rules['china.tigers'], 1),
        Piece.deploy(5, a, rules['japan.coast'], 2),
      ],
    );
    final t = play(s, const Play(0));
    expect(t.state.a.hand, ['japan.scout']);
    expect((t.state.piece(3)!.attack, t.state.piece(3)!.health), (4, 4));
    for (final i in [4, 5]) {
      expect(t.state.piece(i)!.attack, s.piece(i)!.attack);
    }
  });
  test('被截获的指令不预演伤害，未揭开的反制和隐蔽单位不泄漏主题', () {
    final s = position(['china.war'], secrets: ['japan.radio']);
    final t = play(s, const Play(0));
    expect(t.state.piece(2)!.health, 20);
    expect(cue(s, t.events, EventType.order).interrupted, isTrue);
    final counter = cue(s, t.events, EventType.reveal);
    expect(CardEffect.of(counter, pack.name)!.motif, Motif.intercept);
    for (final e in [
      const GameEvent(EventType.secretSet, side: b, cardId: 'japan.radio'),
      const GameEvent(EventType.deploy, source: 3, side: b),
      const GameEvent(EventType.attack, source: 3, target: 1),
    ]) {
      final hidden = BattleCue.visible(e, [Piece.hidden(3, b, 1)], rules, a);
      expect(CardEffect.of(hidden, pack.name), isNull);
    }
  });

  test('自定义卡名、兵种、范围分别决定主题、武器和落点', () {
    final s = position(
      [],
      field: [Piece.deploy(3, a, rules['china.katyusha'], 1)],
    );
    final fx = BattleCue.visible(
      const GameEvent(EventType.attack, source: 3, target: 2),
      s.pieces,
      rules,
      a,
    );
    expect(fx.kind, CardKind.artillery);
    expect(CardEffect.of(fx, pack.name)!.motif, Motif.rockets);
    final c = BattleCue(
      const GameEvent(EventType.order),
      card: rules['tide.salvo'],
    );
    expect(CardEffect.of(c, (_) => '跨江火箭')!.motif, Motif.rockets);
    expect(CardEffect.of(c, (_) => '雪岭伏兵')!.motif, Motif.mines);
    expect(CardEffect.of(c, (_) => '医疗物资')!.motif, Motif.repair);
    for (final card in rules.cards.values.where((c) => c.collectible)) {
      final event = card.kind.isUnit
          ? EventType.deploy
          : card.kind == CardKind.order
          ? EventType.order
          : EventType.reveal;
      final art = CardEffect.of(
        BattleCue(GameEvent(event), card: card),
        pack.name,
      )!;
      if (!card.kind.isUnit) {
        expect(art.motif, isNot(Motif.weapon), reason: card.id);
      }
      if (card.clearsBoard && !card.kind.isUnit) {
        expect(art.area, isTrue, reason: card.id);
      }
    }
  });
}
