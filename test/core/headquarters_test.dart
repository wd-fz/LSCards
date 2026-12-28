import 'package:lscards/core/core.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/state/card_effect.dart';
import 'package:test/test.dart';

import '../../tool/bundled_pack.dart';
import 'fixture.dart' as f;

void main() {
  final pack = expandedCatalog();
  final rules = pack.rules;
  final engine = GameEngine(rules);
  const a = Side.a, b = Side.b;
  MatchState setup({
    String unit = 'tide.eel',
    String? secret,
    String? order,
    int hp = 1,
  }) => MatchState(
    a: Commander(faction: 'china', credits: 12, capacity: 12, hand: [?order]),
    b: Commander(faction: 'china', credits: 8, capacity: 8, secrets: [?secret]),
    phase: Phase.battle,
    turn: 10,
    rng: 82,
    nextUid: 5,
    pieces: [
      Piece.deploy(1, a, rules['china.hq'], 0).copyWith(health: 1),
      Piece.deploy(2, b, rules['china.hq'], 0).copyWith(health: hp),
      Piece.deploy(4, b, rules['ridge.engineer'], 1),
      Piece.deploy(
        3,
        a,
        rules[unit],
        0,
        fresh: false,
      ).copyWith(lane: Lane.front),
    ],
  );
  BattleCue finish(MatchState position, GameAction move, {Side winner = a}) {
    final result = engine.apply(position, a, move);
    expect(result.accepted, isTrue);
    expect(result.state.winner, winner);
    final event = GameEvent.fromJson(
      result.events.singleWhere((e) => e.type == EventType.victory).toJson(),
    );
    expect(event.target, winner == a ? 2 : 1);
    final cue = BattleCue.visible(event, result.state.pieces, rules, a);
    expect(cue.finale, isTrue);
    expect(cue.durationMs, greaterThan(1000));
    expect(cue.sound, winner == a ? BattleSound.victory : BattleSound.defeat);
    return cue;
  }

  const hit = Attack(3, 2);
  test('致命攻击和攻击前伤害保留公开兵种、卡名和落点', () {
    for (final id in [
      'tide.marines',
      'china.sabre',
      'tide.coast',
      'china.katyusha',
      'tide.eel',
      'tide.tern',
      'tide.night',
    ]) {
      final cue = finish(setup(unit: id), hit);
      expect(cue.card?.id, id);
      expect(cue.kind, rules[id].kind);
      expect(cue.event.source, 3);
    }
    final blade = finish(setup(unit: 'china.sabre'), hit);
    expect(CardEffect.of(blade, pack.name)?.motif, Motif.blade);
    final rockets = finish(setup(unit: 'china.katyusha'), hit);
    expect(CardEffect.of(rockets, pack.name)?.motif, Motif.rockets);
    final custom = finish(setup(), hit);
    expect(CardEffect.of(custom, (_) => '闪电突击车')?.motif, Motif.lightning);
    expect(CardEffect.of(custom, (_) => '冰霜突击车')?.motif, Motif.frost);
  });
  test('指令、反制和反弹按真正摧毁总部的牌表现', () {
    const play = Play(0, target: 4);
    for (final id in ['tide.salvo', 'china.sunset']) {
      final cue = finish(
        setup(order: id),
        id == 'china.sunset' ? const Play(0, target: 2) : play,
      );
      expect(cue.card?.id, id);
      expect(cue.kind, CardKind.order);
    }
    for (final id in [
      'ridge.jam',
      'china.tooth',
      'china.blue',
      'china.alliance',
    ]) {
      final cue = finish(
        setup(
          order: 'tide.salvo',
          secret: id,
          hp: id == 'china.alliance' ? 12 : 1,
        ),
        id == 'ridge.jam' ? play : hit,
        winner: b,
      );
      expect(cue.kind, CardKind.counter, reason: id);
      expect(cue.card?.id, id);
      expect(cue.event.source, isNull);
    }
    // A revealed response that never gets to fire cannot steal the kill.
    expect(finish(setup(secret: 'china.alliance'), hit).card?.id, 'tide.eel');
  });
  test('疲劳和隐蔽来源使用无卡名的收尾，认输和普通伤害不触发', () {
    final fatigue = finish(setup(), const EndTurn());
    expect(fatigue.card, isNull);
    final resign = engine.apply(setup(), a, const Resign());
    expect(resign.events.last.target, isNull);
    expect(
      BattleCue.visible(
        resign.events.last,
        resign.state.pieces,
        rules,
        a,
      ).durationMs,
      0,
    );
    expect(
      engine
          .apply(setup(hp: 12), a, hit)
          .events
          .any((e) => e.type == EventType.victory),
      isFalse,
    );
    final secret = f.card(
      'concealed',
      CardKind.infantry,
      traits: [Trait.covert],
      abilities: [
        Ability(Trigger.turnEnd, [f.ping]),
      ],
    );
    final game = f.engine([secret]);
    final result = f.act(
      f.arena().copyWith(
        pieces: [
          f.unit(1, a, 'hq', 0),
          f.unit(2, b, 'hq', 0).copyWith(health: 1),
          f.unit(3, a, secret.id, 1, game: game),
        ],
      ),
      const EndTurn(),
      game: game,
    );
    expect(result.events.last.type, EventType.victory);
    expect(result.events.last.cardId, isNull);
    expect(result.events.last.source, isNull);
  });
}
