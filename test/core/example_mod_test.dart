import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test('示例模组的联合卡组可开局，海崖救援队获得山地加成并让总部突破初始防御', () {
    const path = 'docs/examples/cape-defense';
    final pack = KPack.decode(File('$path.kpack').readAsBytesSync());
    final rules = pack.rules;
    final deck = Deck.fromCode(
      File('$path.txt').readAsStringSync().trim(),
      rules,
    );
    expect(deck.cards.length, 39);
    expect(
      deck.cards.where((id) => rules[id].faction == deck.ally),
      hasLength(12),
    );
    expect(rules.factions[deck.ally]!.allyOnly, isTrue);
    expect(
      rules.cards.values.where(
        (c) => c.faction == deck.ally && c.rarity == Rarity.elite,
      ),
      isEmpty,
    );
    const rescue = 'custom.1';
    expect(deck.counts[rescue], 2);
    expect(rules[rescue].rarity, Rarity.special);
    expect(pack.description(rescue), '山地\n部署 · 己方总部 +2 防御。');
    final game = GameEngine(rules);
    final initial = game.start(deck.loadout, deck.loadout, seed: 18);
    final state = initial.copyWith(
      phase: Phase.battle,
      turn: 4,
      a: initial.a.copyWith(
        credits: 3,
        capacity: 3,
        hand: ['faction-2.unit-8', rescue],
      ),
    );
    final first = act(state, const Play(0, slot: 0), game: game).state;
    final second = act(first, const Play(0, slot: 0), game: game).state;
    final troop = second.pieces.singleWhere((p) => p.cardId == rescue);
    expect((troop.attack, troop.health), (3, 4));
    expect(second.piece(1)!.health, 22);
    expect(second.a.credits, 0);
  });
}
