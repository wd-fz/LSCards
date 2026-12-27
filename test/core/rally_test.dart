import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/edit.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final book = pack.rules;
  final before = pack.beforeRally!;
  final recruit = card(
    'recruit',
    CardKind.infantry,
    hp: 1,
    abilities: [
      Ability(Trigger.death, [
        const Effect(EffectType.summon, token: 'river.home'),
      ]),
    ],
  );
  final g = GameEngine(
    RuleBook(
      cards: [...baseCards, recruit, ...book.cards.values],
      factions: [const Faction('n', 'hq'), ...book.factions.values],
    ),
  );
  Piece enemy(int uid, String card, {bool front = false}) =>
      unit(uid, Side.b, card, uid - 3, game: g, front: front);
  Piece ally(String card, {bool front = false}) =>
      unit(8, Side.a, card, 0, game: g, front: front);
  Transition go(MatchState s, GameAction move) => act(s, move, game: g);
  Transition cast(String id, List<Piece> pieces) =>
      go(arena(hand: [id], pieces: pieces, hqSlot: 4), const Play(0));

  test('实战第 78、86 步可以接手，收缴的两张牌在回放和重连后仍一致', () async {
    final log = MatchLog.decode(
      File('docs/replays/v1.8.0.txt').readAsStringSync(),
    );
    final replay = ReplayTimeline.verify(pack, log);
    expect(
      replay.events(78).where((e) => e.type == EventType.death),
      hasLength(3),
    );
    expect(
      replay.events(86).where((e) => e.type == EventType.salvage),
      hasLength(2),
    );
    for (final step in [78, 86]) {
      final action = log.actions[step - 1];
      final game = replay.rehearse(pack, step - 1);
      addTearDown(game.close);
      expect(game.active, Side.b);
      expect(
        (await game.dispatch(action.playerId, action.action)).accepted,
        isTrue,
      );
      expect(game.stateHash, log.actions[step].beforeHash);
    }
    final saved = MatchLog.fromJson({
      ...log.toJson(),
      'actions': log.actions.take(86).map((e) => e.toJson()).toList(),
      'finalHash': log.actions[86].beforeHash,
    });
    final resumed = MatchController.resume(pack, saved);
    addTearDown(resumed.close);
    final hand = resumed.view(Side.b).hand;
    expect(hand, replay.view(86, Side.b).hand);
    expect(
      hand
          .map((id) => book[id])
          .where((c) => c.traits.contains(Trait.captured)),
      hasLength(2),
    );
    expect(
      resumed.view(Side.a).opponent.revealed.values,
      isNot(contains(hand.last)),
    );
  });

  test('十国各有一张群解和一个单位，五套预组均能直接使用', () {
    expect(before.rules.cards, hasLength(357));
    expect(pack.rulesForLog(before.rulesHash), same(before));
    final added = pack.beforeSupply!.rules.cards.values.where(
      (c) => !before.rules.cards.containsKey(c.id),
    );
    expect(added, hasLength(20));
    expect(added.where((c) => c.promotes), hasLength(3));
    expect(added.where((c) => c.exile.isNotEmpty), hasLength(5));
    expect(added.where((c) => c.traits.contains(Trait.salvage)), hasLength(3));
    for (final f in before.rules.factions.values) {
      final cards = added.where((c) => c.faction == f.id);
      expect(cards, hasLength(2));
      expect(cards.where((c) => c.clearsBoard), hasLength(1));
      expect(cards.where((c) => c.kind.isUnit), hasLength(1));
      if (f.allyOnly) {
        expect(cards.any((c) => c.rarity == Rarity.elite), isFalse);
      }
    }
    for (final deck in presets(pack.beforeManuscript!, strict: true)) {
      final batch = deck.cards.where(
        (id) =>
            pack.beforeSupply!.rules.cards.containsKey(id) &&
            !before.rules.cards.containsKey(id),
      );
      expect(batch, hasLength(4));
      expect(batch.where((id) => book[id].clearsBoard), hasLength(2));
      expect(deck.alliedCount(book), 12);
    }
  });

  test('流亡可走主国或同一个盟国，导入与选择顺序无关，不能借第三国或突破复制上限', () {
    const card = 'dune.strider';
    final home = Deck('main', 'ridge', [card], ally: 'reef');
    expect(home.alliedCount(book), 0);
    expect(home.inspect(book), {DeckIssue.size});
    final filled = home.fill(book);
    expect(Deck.fromCode(filled.code, book).cards, filled.cards);
    expect(filled.alliedCount(book), allyLimit);
    for (final ids in [
      [card, 'ridge.guard'],
      ['ridge.guard', card],
    ]) {
      final d = Deck('exile', 'pine', ids);
      expect(d.partner(book), 'ridge');
      expect(d.alliedCount(book), 2);
      expect(d.additionIssue(book, 'dune.fuel'), DeckIssue.allies);
      expect(d.inspect(book), {DeckIssue.size});
    }
    final open = Deck('open', 'pine', [card]);
    expect(open.additionIssue(book, 'ridge.guard'), isNull);
    expect(open.additionIssue(book, 'dune.fuel'), isNull);
    expect(
      Deck('full', 'ridge', List.filled(3, card)).additionIssue(book, card),
      DeckIssue.copies,
    );
    expect(
      Deck(
        'foreign',
        'river',
        List.filled(12, 'ridge.guard'),
        ally: 'ridge',
      ).additionIssue(book, card),
      DeckIssue.allyLimit,
    );
    expect(
      Deck('third', 'river', [card], ally: 'pine').inspect(book),
      contains(DeckIssue.allies),
    );
  });

  test('收缴指令逐个复制，限制成本，保留行动费和印刷能力，原牌与规则哈希不变', () {
    final h = pack.rulesHash;
    final result = cast('forge.scrap', [
      enemy(3, 'ridge.basalt').copyWith(health: 2, attack: 9, traits: const []),
      enemy(4, 'tide.scout'),
      enemy(5, 'tide.guard'),
    ]);
    expect(
      result.events.where((e) => e.type == EventType.salvage),
      hasLength(2),
    );
    expect(result.state.b.discard, containsAll(['ridge.basalt', 'tide.scout']));
    final hand = result.state.a.hand;
    expect(hand, hasLength(2));
    final copy = book[hand.first];
    expect(
      (
        copy.faction,
        copy.cost,
        copy.attack,
        copy.health,
        copy.operation,
        copy.armor,
      ),
      ('forge', 3, 1, 1, 2, 2),
    );
    expect(copy.traits, containsAll([Trait.armor, Trait.captured]));
    expect(copy.collectible, isFalse);
    expect(book[hand.last].cost, 1);
    expect(book[hand.last].abilities, book['tide.scout'].abilities);
    expect(pack.name(copy.id), pack.name('ridge.basalt'));
    expect(pack.description(copy.id), contains('被收缴'));
    expect(pack.artwork(copy.id), same(pack.artwork('ridge.basalt')));
    expect(book.cards.containsKey(copy.id), isFalse);
    expect(book['ridge.basalt'].attack, 5);
    expect(pack.rulesHash, h);
    expect(g.view(result.state, Side.b).opponent.revealed, isEmpty);
    final restored = MatchState.fromJson(result.state.toJson());
    expect(restored.hash, result.state.hash);
    final next = go(
      restored.copyWith(a: restored.a.copyWith(credits: 3)),
      const Play(0, slot: 0),
    );
    expect(next.state.piece(20)!.cardId, copy.id);
    expect(next.state.piece(20)!.health, 1);
    expect(next.state.a.credits, 0);
    expect(
      book.salvage('pine', copy.id).id,
      book.salvage('pine', 'ridge.basalt').id,
    );
    expect(
      Deck('no', 'forge', [copy.id]).inspect(book),
      contains(DeckIssue.unknown),
    );
    expect(
      () => GameEngine(book).start(
        (faction: 'ridge', cards: hand),
        (faction: 'tide', cards: hand),
        seed: 2,
      ),
      throwsFormatException,
    );
  });

  test('收缴看击毁来源和回合，互换也能收缴，反击、反制和非致命伤不送牌', () {
    final trade = go(
      arena(
        pieces: [ally('ember.gleaners', front: true), enemy(3, 'ridge.guard')],
      ),
      const Attack(8, 3),
    );
    expect(trade.state.piece(8), isNull);
    expect(book[trade.state.a.hand.single].faction, 'ember');
    final defense = go(
      arena(
        pieces: [
          ally('foot', front: true).copyWith(health: 1),
          enemy(3, 'ridge.winch'),
        ],
      ),
      const Attack(8, 3),
    );
    expect(defense.state.piece(8), isNull);
    expect(defense.state.b.hand, isEmpty);
    final canceled = go(
      arena(
        pieces: [ally('ridge.winch', front: true), enemy(3, 'tide.scout')],
        secrets: ['counter'],
      ),
      const Attack(8, 3),
    );
    expect(canceled.state.a.hand, isEmpty);
    expect(canceled.state.piece(3), isNotNull);
    expect(
      cast('forge.scrap', [enemy(3, 'ridge.guard')]).state.a.hand,
      isEmpty,
    );
  });

  test('收缴手牌上限与重复单位按实体计数', () {
    final result = go(
      arena(
        hand: ['forge.scrap', ...List.filled(handLimit - 1, 'foot')],
        pieces: [enemy(3, 'tide.scout'), enemy(4, 'tide.scout')],
      ),
      const Play(0),
    );
    expect(result.state.a.handSize, handLimit);
    expect(
      result.events.where((e) => e.type == EventType.overdraw),
      hasLength(1),
    );
    expect(result.state.a.discard, contains(result.state.a.hand.last));
  });

  test('群伤同时击毁，亡计援军不受同一波波及，隐蔽、免疫、友军和总部不受伤', () {
    final result = cast('tide.breakwater', [
      enemy(3, 'recruit'),
      enemy(4, 'ridge.guard'),
      enemy(5, 'dusk.ferryman'),
      enemy(6, 'tide.scout').copyWith(immune: true),
      ally('foot'),
    ]);
    final events = result.events.map((e) => e.type).toList();
    expect(
      events.lastIndexOf(EventType.damage),
      lessThan(events.indexOf(EventType.death)),
    );
    expect(
      events.lastIndexOf(EventType.death),
      lessThan(events.indexOf(EventType.deploy)),
    );
    expect(result.state.piece(3), isNull);
    expect(result.state.piece(4), isNull);
    expect(result.state.piece(5)!.health, 2);
    expect(result.state.piece(6)!.health, 1);
    expect(result.state.piece(8)!.health, 4);
    expect(result.state.piece(20)!.health, 2);
    expect(result.state.piece(2)!.health, 9);
  });

  test('低攻消灭按即时攻击力判断，不触发受伤或晋升，仍触发亡计', () {
    final result = cast('ridge.fault', [
      enemy(3, 'river.reeds'),
      enemy(4, 'tide.scout').boost(2, 0),
      enemy(5, 'tide.diver'),
    ]);
    expect(result.state.piece(3), isNull);
    expect(result.state.piece(4), isNotNull);
    expect(result.state.piece(5), isNull);
    expect(result.state.piece(2)!.health, 12);
    expect(
      result.events.where(
        (e) => e.type == EventType.damage || e.type == EventType.promote,
      ),
      isEmpty,
    );
  });

  test('前线、空军、回手和多段齐射分开筛选', () {
    final sand = cast('dune.sandwall', [
      enemy(3, 'ridge.guard', front: true),
      enemy(4, 'tide.scout'),
    ]);
    expect(sand.state.piece(3), isNull);
    expect(sand.state.piece(4), isNotNull);
    expect(sand.state.a.hand, ['foot']);
    final air = cast('reef.skywall', [
      enemy(3, 'bomb'),
      enemy(4, 'plane'),
      enemy(5, 'foot'),
    ]);
    expect(air.state.b.discard, containsAll(['bomb', 'plane']));
    expect(air.state.piece(5)!.health, 4);
    final wave = cast('river.deluge', [
      enemy(3, 'tide.diver'),
      enemy(4, 'tide.scout'),
    ]);
    expect(wave.state.b.hand, containsAll(['tide.diver', 'tide.scout']));
    expect(wave.state.b.discard, isEmpty);
    expect(wave.state.piece(2)!.health, 9);
    final rockets = cast('frost.rockets', [
      enemy(3, 'ridge.basalt'),
      enemy(4, 'foot'),
    ]);
    expect(rockets.state.piece(3)!.health, 2);
    expect(rockets.state.piece(4)!.health, 2);
    expect(
      cast('ember.broadside', [
        ally('foot', front: true),
        enemy(3, 'ridge.guard'),
      ]).state.piece(3),
      isNull,
    );
    expect(cast('pine.avalanche', [enemy(3, 'foot')]).state.piece(3), isNull);
  });

  test('老兵按击毁、受伤存活和进入前线晋升，保留已用行动且只晋升一次', () {
    final won = go(
      arena(pieces: [ally('tide.kestrel'), enemy(3, 'tide.scout')]),
      const Attack(8, 3),
    );
    final ace = won.state.piece(8)!;
    expect((ace.attack, ace.health, ace.attacks), (5, 5, 1));
    expect(ace.has(Trait.veteran), isTrue);
    expect(g.view(won.state, Side.a).legal.whereType<Attack>(), isEmpty);
    final hurt = cast('forge.scrap', [enemy(3, 'river.reeds').boost(5, 1)]);
    final promoted = hurt.state.piece(3)!;
    expect((promoted.attack, promoted.health, promoted.maxHealth), (4, 5, 5));
    final hurtAgain = go(
      hurt.state.copyWith(a: hurt.state.a.copyWith(hand: ['strike'])),
      const Play(0, target: 3),
    );
    expect(hurtAgain.state.piece(3)!.health, 2);
    expect(
      hurtAgain.events.map((e) => e.type),
      isNot(contains(EventType.promote)),
    );
    final march = go(
      arena(
        pieces: [ally('pine.ropeway'), unit(7, Side.a, 'foot', 0, front: true)],
      ),
      const Advance(8, 1),
    );
    expect(march.state.piece(8)!.has(Trait.veteran), isTrue);
    expect(march.state.piece(8)!.moved, isTrue);
    final silent = ally('pine.ropeway').suppress(book['pine.ropeway']);
    expect(
      go(
        arena(pieces: [silent]),
        const Advance(8, 0),
      ).state.piece(8)!.has(Trait.veteran),
      isFalse,
    );
  });
}
