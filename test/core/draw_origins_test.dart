import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test('抽取与生成的同名牌分别追踪，抽牌事件和对手视角没有手牌身份', () {
    final g = engine([
      spell('supply', const [
        Effect(EffectType.draw, amount: 1),
        Effect(EffectType.create, token: 'foot'),
      ]),
    ]);
    final start = arena(hand: ['supply', 'foot'], deck: ['foot']);
    final result = act(start, const Play(0), game: g);
    final draws = result.events.where((e) => e.type == EventType.draw).toList();
    expect(draws, hasLength(2));
    final mine = g.view(result.state, Side.a);
    final theirs = g.view(result.state, Side.b);
    expect(mine.hand, ['foot', 'foot', 'foot']);
    for (final (i, event) in draws.indexed) {
      expect(mine.drawOrigins?[event], i + 1);
      expect(theirs.drawOrigins?[event], isNull);
      expect(event.toJson(), {'type': 'draw', 'side': 'a'});
    }
    final restored = MatchState.fromJson(result.state.toJson());
    expect(restored.a.drawOrigins, isNull);
    expect(restored.hash, result.state.hash);
    final replay = act(start, const Play(0), game: g);
    expect(replay.state.hash, result.state.hash);
    expect(replay.state.a.drawOrigins?[draws.first], isNull);
  });
}
