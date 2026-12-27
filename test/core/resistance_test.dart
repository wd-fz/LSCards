import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  // 测试用例只引用独立夹具，不为未核对的手稿卡设定名称或数值。
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final pack = base.withCard(
    base.rules['tide.scout'].copyWith(
      id: 'tide.resist',
      traits: [Trait.resistance],
      resistance: 3,
      health: 4,
      abilities: [],
    ),
    title: '测试',
    text: '抵抗 3',
    appearance: base.style('tide.scout'),
  );
  final game = engine([
    pack.rules['tide.resist'],
    card(
      'guarded',
      CardKind.infantry,
      armor: 1,
      traits: [Trait.armor, Trait.resistance],
    ).copyWith(resistance: 1),
    card(
      'soldier',
      CardKind.infantry,
      hp: 2,
      traits: [Trait.resistance],
    ).copyWith(resistance: 1, token: true),
    spell('muster', [
      const Effect(EffectType.summon, amount: 2, token: 'soldier'),
    ]),
    spell('grant', [
      const Effect(
        EffectType.grant,
        trait: Trait.resistance,
        selector: Selector(Target.manual, side: Allegiance.ally),
      ),
    ]),
    spell('silence', [
      const Effect(
        EffectType.suppress,
        selector: Selector(Target.manual, side: Allegiance.ally),
      ),
    ]),
    card(
      'cancelUnit',
      CardKind.counter,
      abilities: [
        Ability(Trigger.enemyPlay, [cancel]),
      ],
    ),
    card(
      'fragile',
      CardKind.infantry,
      hp: 1,
      traits: [Trait.resistance],
      abilities: [
        Ability(Trigger.deploy, [ping]),
        Ability(Trigger.death, [const Effect(EffectType.draw)]),
      ],
    ).copyWith(resistance: 1, token: true),
    spell('twins', [
      const Effect(EffectType.summon, amount: 2, token: 'fragile'),
    ]),
  ]);
  Transition step(MatchState s, GameAction a) => act(s, a, game: game);
  Piece troop(String id, Side side, {bool front = false}) =>
      unit(3, side, id, 0, game: game, front: front);

  final rules = game.rules;

  test('抵抗按自身层数自伤，不伤总部，重甲不减免，跨线同伴能支援', () {
    const id = 'guarded';
    final card = rules[id];
    expect((card.resistance, card.armor), (1, 1));
    for (final owner in Side.values) {
      final s = arena(
        hand: [id],
        pieces: [troop('tide.resist', owner, front: true)],
      );
      final t = step(s, const Play(0, slot: 0));
      final ally = owner == Side.a;
      final u = t.state.piece(20)!;
      expect(u.health, card.health + (ally ? 1 : -1));
      expect(u.maxHealth, card.health + (ally ? 1 : 0));
      expect(
        u.health,
        resistanceEntry(s.pieces, Side.a, card).healthAfter(card.health),
      );
      expect(t.state.piece(1)!.health, 9);
      expect(t.state.piece(2)!.health, 9);
      expect(t.state.piece(3)!.health, rules['tide.resist'].health);
      expect(MatchState.fromJson(t.state.toJson()).hash, t.state.hash);
    }
  });

  test('先结算反制，取消部署时不扣防。多层抵抗在入场时只结算一次', () {
    const leader = 'tide.resist';
    final s = arena(hand: [leader], secrets: ['cancelUnit']);
    final t = step(s, const Play(0, slot: 0));
    expect(t.events.map((e) => e.type), isNot(contains(EventType.damage)));
    expect(t.state.piece(20), isNull);
    final alone = step(arena(hand: [leader]), const Play(0, slot: 0));
    expect(alone.state.piece(20)!.health, 1);
    expect(
      alone.events.singleWhere((e) => e.type == EventType.damage).value,
      3,
    );
    final withAlly = step(
      arena(hand: [leader], pieces: [troop('guarded', Side.a)]),
      const Play(0, slot: 0),
    );
    final u = withAlly.state.piece(20)!;
    expect((u.attack, u.health, u.maxHealth), (rules[leader].attack, 7, 7));
    final later = step(
      step(withAlly.state, const EndTurn()).state,
      const EndTurn(),
    ).state;
    expect(later.piece(20)!.health, 7);
  });

  test('同批召唤逐个入场。前一名自伤阵亡会触发亡计，不支援下一名，也不再触发部署', () {
    final two = step(arena(hand: ['muster']), const Play(0));
    expect(two.state.piece(20)!.health, 1);
    expect(two.state.piece(21)!.health, 3);
    final fallen = step(arena(hand: ['twins']), const Play(0));
    expect(fallen.events.where((e) => e.type == EventType.death), hasLength(2));
    expect(fallen.state.a.hand, ['foot', 'gun']);
    expect(fallen.state.piece(2)!.health, 9);
    expect(fallen.state.pieces, hasLength(2));
  });

  test('在场授予抵抗可以叠加，不额外回血，抑制后不能再支援', () {
    const wire = 'grant';
    var s = arena(
      cp: 12,
      hand: [wire, wire, wire, 'silence', 'soldier'],
      pieces: [troop('guarded', Side.a)],
    );
    final hp = s.piece(3)!.health;
    for (final stacks in [2, 3, 4]) {
      s = step(s, const Play(0, target: 3)).state;
      expect((s.piece(3)!.resistance, s.piece(3)!.health), (stacks, hp));
    }
    s = step(s, const Play(0, target: 3)).state;
    expect(s.piece(3)!.resistance, 0);
    expect(s.piece(3)!.has(Trait.resistance), isFalse);
    s = step(s, const Play(0, slot: 0)).state;
    expect(s.piece(20)!.health, 1);
  });

  test('制卡、分享码和存档保留抵抗。非法层数不可进入对局', () {
    final face = CardDraft.load(pack, 'tide.resist');
    final restored = CardDraft.fromCode(face.share(pack, pack)).card;
    expect(restored.resistance, 3);
    expect(face.kind(CardKind.order).card.resistance, 0);
    for (final n in [-1, 0, 100]) {
      final errors = const CardLinter().inspect(
        restored.copyWith(resistance: n),
        rules,
      );
      expect(errors.map((e) => e.code), contains('resistance.invalid'));
    }
    expect(base.rules['tide.scout'].toJson(), isNot(contains('resistance')));
    expect(unit(1, Side.a, 'foot', 0).toJson(), isNot(contains('resistance')));
  });
}
