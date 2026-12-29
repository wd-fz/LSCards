import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:test/test.dart';

import 'fixture.dart';
import '../../tool/test_archives.dart' show testArchive;

void main() {
  test('侦听中队单卡导入海角防线，保留原牌并依序侦察和接管前线', () async {
    final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
    final mod = KPack.decode(
      testArchive('docs/examples/cape-defense.kpack').readAsBytesSync(),
    );
    final code = File('docs/examples/signal-team.lscard').readAsStringSync();
    final incoming = CardDraft.fromCode(code, pack: mod, base: base);
    expect(incoming.title, '侦听中队');
    expect(incoming.automatic, isTrue);
    expect(incoming.text, contains('情报 2'));
    expect(incoming.text, contains('至少 2 张明牌'));
    expect(mod.name(incoming.card.id), '海崖救援队');
    final unit = incoming.forFaction(mod, mod.rules.mainFactions.first.id);
    final id = CardDraft.freeId(mod);
    final ready = unit.copyWith(card: unit.card.copyWith(id: id));
    expect(ready.inspect(mod), isEmpty);
    final pack = ready.apply(mod, ready.text);
    expect(pack.name('custom.1'), '海崖救援队');
    expect(pack.name(id), '侦听中队');
    expect(pack.files['assets/art/${pack.style(id).art}'], isNotEmpty);
    final game = sandbox(pack, id, base).session;
    addTearDown(game.close);
    expect(game.view!.opponent.revealed, isEmpty);
    expect(game.view!.front, Side.b);
    final result = await game.submit(const Play(0, slot: 0, target: 6));
    expect(result.accepted, isTrue);
    expect(game.view!.opponent.revealed, hasLength(2));
    expect(game.view!.front, Side.a);
    expect(game.view!.piece(6)!.origin, Side.b);
    expect(
      game.view!.pieces.singleWhere((u) => u.cardId == id).has(Trait.covert),
      isTrue,
    );
  });

  test('示例模组的联合卡组可开局，海崖救援队获得山地加成并让总部突破初始防御', () {
    const path = 'docs/examples/cape-defense';
    final pack = KPack.decode(testArchive('$path.kpack').readAsBytesSync());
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
