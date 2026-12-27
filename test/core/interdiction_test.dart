import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final rules = pack.rules;
  final g = engine(rules.cards.values.toList());
  Transition play(MatchState s, GameAction a) => act(s, a, game: g);

  test('十国各有一张新跳费和破坏牌，五套联合预组全覆盖', () {
    final old = pack.beforeInterdiction!;
    final edition = pack.beforeManuscript!;
    final added = edition.rules.cards.values.where(
      (c) => !old.rules.cards.containsKey(c.id),
    );
    expect(added.length, 20);
    expect(
      added.map((c) => pack.style(c.id).index),
      unorderedEquals(List.generate(20, (i) => i)),
    );
    for (final f in edition.rules.factions.values) {
      final pair = added.where((c) => c.faction == f.id);
      expect(pair.where((c) => c.addsSlots), hasLength(1));
      expect(pair.where((c) => c.destroysSlots), hasLength(1));
      for (final card in pair) {
        expect(card.collectible, isTrue);
        expect(pack.description(card.id), contains('指挥点槽'));
        if (f.allyOnly) expect(card.rarity, isNot(Rarity.elite));
      }
    }
    final ids = added.map((c) => c.id).toSet();
    final decks = presets(edition, strict: true);
    expect(
      decks.expand((d) => d.cards).where(ids.contains),
      unorderedEquals(ids),
    );
    for (final deck in decks) {
      expect(deck.cards.where((id) => rules[id].addsSlots), hasLength(4));
      expect(deck.cards.where((id) => rules[id].destroysSlots), hasLength(2));
      expect(deck.alliedCount(rules), 12);
    }
  });

  test('摧毁最多扣到 0，不动本回合的点数，按剩余槽数自然增长', () {
    for (var n = 0; n <= 24; n++) {
      final initial = arena(hand: ['ridge.demolition']);
      final before = initial.copyWith(
        b: initial.b.copyWith(capacity: n, credits: 19),
      );
      final t = play(before, const Play(0));
      final lost = n < 2 ? n : 2;
      expect(t.state.b.capacity, n - lost);
      expect(t.state.b.credits, 19);
      expect(t.state.a.credits, 3);
      expect(t.state.a.capacity, 8);
      expect(
        t.events
            .where((e) => e.type == EventType.capacity)
            .map((e) => (e.side, e.value)),
        [if (lost > 0) (Side.b, -lost)],
      );
      expect(MatchState.fromJson(t.state.toJson()).hash, t.state.hash);
      final next = play(t.state, const EndTurn()).state.b;
      final refill = n - lost < 12 ? n - lost + 1 : n - lost;
      expect((next.credits, next.capacity), (refill, refill));
    }
  });

  test('敌方损失槽后仍能花完原有点数，盟国亡计只结算一次', () {
    final original = arena(
      cp: 5,
      hand: ['strike', 'gun'],
      pieces: [unit(3, Side.b, 'forge.cablecut', 0, game: g)],
    );
    final before = original.copyWith(a: original.a.copyWith(credits: 7));
    final t = play(before, const Play(0, target: 3));
    expect(t.state.piece(3), isNull);
    expect(t.state.a.capacity, 4);
    expect(t.state.a.credits, 6);
    expect(t.state.b.capacity, 3);
    expect(t.events.singleWhere((e) => e.type == EventType.capacity).value, -1);
    final second = play(t.state, const Play(0, slot: 0)).state;
    expect((second.a.credits, second.a.capacity), (5, 4));
  });

  test('已触发的反制可以拦截摧毁指令', () {
    final mod = engine([
      rules['ridge.demolition'],
      card(
        'veto',
        CardKind.counter,
        abilities: [
          Ability(Trigger.enemyPlay, [cancel]),
        ],
      ),
    ]);
    final t = act(
      arena(hand: ['ridge.demolition'], secrets: ['veto']),
      const Play(0),
      game: mod,
    );
    expect(t.state.b.capacity, 3);
    expect(t.state.a.credits, 3);
    expect(t.events.where((e) => e.type == EventType.capacity), isEmpty);
  });

  test('部署瞄准敌方，定向指令和后续效果各自结算', () {
    final s = arena(
      cp: 12,
      hand: ['reef.skimmer', 'pine.rockfall'],
      pieces: [unit(3, Side.b, 'foot', 0)],
    );
    final deployed = play(s, const Play(0, slot: 0)).state;
    expect(deployed.b.capacity, 2);
    final t = play(deployed, const Play(0, target: 3)).state;
    expect(t.piece(3)!.health, 1);
    expect(t.b.capacity, 1);
    expect(t.a.capacity, 12);
    expect(t.a.credits, 2);
  });

  test('混合跳费先填充再加空槽，达到上限不虚增；无槽也会结算其他效果', () {
    for (final n in [12, 23, 24]) {
      final start = arena(cp: n, hand: ['dune.drill', 'dune.oiltrain']);
      final t = play(
        start.copyWith(b: start.b.copyWith(capacity: 0)),
        const Play(0),
      ).state;
      expect(t.a.capacity, n == 12 ? 14 : 24);
      expect(t.a.credits, n - 4 + (n == 24 ? 0 : 1));
      final next = play(t, const Play(0)).state;
      expect(next.b.capacity, 0);
      expect(next.a.credits, t.a.credits - 2);
    }
  });

  test('人机在对手无槽时保留纯破坏指令', () {
    final s = arena(cp: 5, hand: ['ridge.demolition']);
    final empty = s.copyWith(b: s.b.copyWith(capacity: 0));
    for (final level in Difficulty.values) {
      final bot = Opponent(g.rules, level: level);
      expect(bot.choose(g.view(empty, Side.a)), isA<EndTurn>());
      expect(bot.choose(g.view(s, Side.a)), isA<Play>());
    }
  });
}
