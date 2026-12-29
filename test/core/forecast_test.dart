import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final foot = unit(3, Side.a, 'foot', 0, front: true);
  final tank = unit(4, Side.b, 'armor', 0);
  final second = unit(5, Side.b, 'armor', 1);
  test('交火按双方实际防御损失显示，伏击先杀、免疫、总部均按交火规则', () {
    for (final target in [
      tank,
      tank.copyWith(immune: true),
      unit(4, Side.b, 'trap', 0),
    ]) {
      final state = arena(pieces: [foot, target]);
      const attack = Attack(3, 4);
      final hits = previewHits(e.rules, e.view(state, Side.a), attack);
      final result = act(state, attack);
      for (final p in [foot, target]) {
        final left = result.state.piece(p.uid)?.health ?? 0;
        expect(hits[p.uid]?.loss, p.health - left);
        expect(hits[p.uid]?.lethal, left == 0);
      }
    }
    final state = arena(pieces: [foot]);
    final hits = previewHits(
      e.rules,
      e.view(state, Side.a),
      const Attack(3, 2),
    );
    expect(hits.keys, [2]);
    expect(hits[2]?.loss, 3);
  });

  test('反制挂起和暗牌的真实身份均不影响可见预测', () {
    Map<int, ProjectedHit> preview(Piece p, {List<String> secrets = const []}) {
      final state = arena(pieces: [foot, p], secrets: secrets);
      return previewHits(e.rules, e.view(state, Side.a), const Attack(3, 4));
    }

    expect(preview(tank), preview(tank, secrets: ['counter']));
    final hidden = preview(tank.copyWith(traits: [Trait.covert]));
    expect(
      hidden,
      preview(unit(4, Side.b, 'trap', 0).copyWith(traits: [Trait.covert])),
    );
    expect(hidden.keys, [4]);
    expect(hidden[4]?.loss, isNull);
    expect(hidden[4]?.uncertain, isTrue);
  });

  test('指令无视重甲，同名目标及范围伤害逐个结算并截断过量伤害', () {
    final game = engine([
      spell('sweep', const [
        strike,
        Effect(
          EffectType.damage,
          selector: Selector(Target.allEnemies),
          amount: 2,
        ),
        ping,
      ]),
    ]);
    final state = arena(pieces: [foot, tank, second], hand: ['sweep']);
    const play = Play(0, target: 4);
    final hits = previewHits(game.rules, game.view(state, Side.a), play);
    expect(hits.keys, unorderedEquals([2, 4, 5]));
    final result = act(state, play, game: game);
    for (final uid in hits.keys) {
      final left = result.state.piece(uid)?.health ?? 0;
      expect(hits[uid]?.loss, state.piece(uid)!.health - left);
      expect(hits[uid]?.lethal, left == 0);
    }
  });

  test('固定范围伤害叠加随机追加伤害时保留确定部分', () {
    final game = engine([
      spell('mixed', const [
        Effect(
          EffectType.damage,
          selector: Selector(Target.allEnemies),
          amount: 2,
        ),
        Effect(
          EffectType.distribute,
          selector: Selector(Target.allEnemies),
          amount: 3,
        ),
      ]),
    ]);
    final view = game.view(
      arena(hand: ['mixed'], pieces: [foot, tank, second]),
      Side.a,
    );
    final hits = previewHits(game.rules, view, const Play(0));
    expect(hits.keys, unorderedEquals([4, 5]));
    for (final hit in hits.values) {
      expect(hit, (loss: 2, lethal: false, uncertain: true));
    }
  });

  test('随机目标仅标记可能命中，预览多次不改变随机数和战局', () {
    final game = engine([
      spell('random', const [
        Effect(
          EffectType.damage,
          selector: Selector(Target.randomEnemy),
          amount: 2,
        ),
      ]),
    ]);
    final state = arena(pieces: [foot, tank, second], hand: ['random']);
    final view = game.view(state, Side.a);
    for (var i = 0; i < 3; i++) {
      final hits = previewHits(game.rules, view, const Play(0));
      expect(hits.keys, unorderedEquals([4, 5]));
      for (final hit in hits.values) {
        expect(hit.uncertain, isTrue);
        expect(hit.loss, isNull);
      }
    }
    expect(state.rng, 12345);
    expect(state.piece(4)!.health, 4);
  });
}
