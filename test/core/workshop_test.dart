import 'dart:io';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/description.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:test/test.dart';

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final ink = RuleText((key, [a, b, c]) {
    final s = base.lookup(key) ?? (throw StateError('No translation for $key'));
    return s
        .replaceAll('{0}', '$a')
        .replaceAll('{1}', '$b')
        .replaceAll('{2}', '$c');
  }, base.name);

  test('generated faces use keyword lines, including deploy and death', () {
    final sample = CardDraft.newUnit(base, '观察员');
    expect(ink.card(sample.card), isEmpty);
    final traits = sample.card.copyWith(traits: [Trait.blitz, Trait.ambush]);
    expect(ink.card(traits), '伏击 · 闪击');
    final abilities = [
      for (final timing in [Trigger.deploy, Trigger.death])
        Ability(timing, [const Effect(EffectType.draw)]),
    ];
    expect(
      ink.card(traits.copyWith(abilities: abilities)),
      '伏击 · 闪击\n部署 · 己方抽 1 张牌。\n亡计 · 己方抽 1 张牌。',
    );
    expect(ink.card(sample.kind(CardKind.order).card), '对敌方总部造成 1 点伤害。');
  });

  test('legacy atlas aliases are only used if a current atlas is present', () {
    final card = CardDraft.load(base, 'tide.scout');
    final old = card.copyWith(look: card.look.copyWith(art: 'tide.png'));
    final code = old.share(base, base);
    expect(CardDraft.fromCode(code).look.art, 'tide.png');
    expect(CardDraft.fromCode(code, pack: base).look.art, 'tide.webp');
  });

  test(
    'new card, nested logic, live diagnostics and portable memory trial',
    () async {
      final d = CardDraft.newUnit(base, '沿海观察员');
      final ability = Ability(
        Trigger.deploy,
        [
          const Effect(
            EffectType.damage,
            amount: 3,
            selector: Selector(Target.enemyHq),
          ),
          const Effect(EffectType.draw),
        ],
        condition: Group(Junction.all, [
          const Check(Predicate.frontline, side: Allegiance.enemy),
          Group(Junction.not, [
            const Check(Predicate.hqHealth, value: 3, compare: Compare.atMost),
          ]),
        ]),
      );
      final free = d.copyWith(
        card: d.card.copyWith(cost: 0, abilities: [ability]),
      );
      expect(free.inspect(base).single.code, 'cost.free');
      final tested = free.copyWith(card: free.card.copyWith(cost: 2));
      expect(tested.inspect(base), isEmpty);
      final text = ink.card(tested.card);
      expect(text, contains('敌方控制前线'));
      expect(text, contains('不满足'));
      expect(text, contains('对敌方总部造成 3 点伤害'));
      final pack = tested.apply(base, text);
      final trial = sandbox(pack, tested.card.id, base);
      final session = trial.session;
      addTearDown(session.close);
      final before = session.view!;
      expect(before.me.credits, creditLimit);
      expect(before.hand.first, tested.card.id);
      expect(before.piece(3)!.has(Trait.guard), isTrue);
      expect(before.piece(4)!.armor, 2);
      expect(
        trial.pack.rules[before.piece(5)!.cardId].kind,
        CardKind.artillery,
      );
      expect(before.front, Side.b);
      expect((await session.submit(const Play(0, slot: 0))).accepted, isTrue);
      final after = session.view!;
      expect(after.me.credits, creditLimit - 2);
      expect(after.piece(2)!.health, before.piece(2)!.health - 3);
      expect(after.hand.length, before.hand.length);
      expect(base.rules.cards.containsKey(tested.card.id), isFalse);
      expect(pack.rules.cards.length, base.rules.cards.length + 1);
      final roundTrip = KPack.decode(pack.encode());
      expect(roundTrip.rulesHash, pack.rulesHash);
      expect(roundTrip.cosmeticHash, pack.cosmeticHash);
      expect(CardDraft.load(roundTrip, tested.card.id).automatic, isTrue);
    },
  );

  test('round trip of edited text and non-destructive artwork, and removal of unreferenced images', () {
    final d = CardDraft.load(base, 'tide.scout');
    final data = Uint8List.fromList([1, 2, 3, 4]);
    final changed = d.useImage(data);
    final draft = changed.copyWith(
      look: changed.look.copyWith(zoom: 2.2, x: .2, ink: .55, foil: true),
      text: '新说明',
      automatic: false,
    );
    final pack = draft.apply(base, 'ignored');
    expect(pack.rulesHash, base.rulesHash);
    expect(pack.cosmeticHash, isNot(base.cosmeticHash));
    expect(pack.description(d.card.id), '新说明');
    final code = draft.share(pack, base);
    final copy = CardDraft.fromCode(code);
    expect(copy.image, data);
    expect(copy.look.toJson(), draft.look.toJson());
    expect(copy.card.toJson(), draft.card.toJson());
    expect(copy.automatic, isFalse);
    final second = copy.copyWith(card: copy.card.copyWith(id: 'extra'));
    final pair = second.apply(pack, '').withoutCard(d.card.id);
    expect(pair.artwork('extra'), data);
    expect(
      pair
          .withoutCard('extra')
          .files
          .containsKey('assets/art/${copy.look.art}'),
      isFalse,
    );
    expect(() => base.withoutCard('tide.hq'), throwsFormatException);
    expect(() => CardDraft.fromCode('LSC1.bad'), throwsFormatException);
    expect(d.share(base, base).length, lessThan(1024));
  });

  test('cannot create an unplayable multi-target spell; all trees have localized sentences', () {
    final d = CardDraft.newUnit(base, '测试');
    final card = d.card.copyWith(
      abilities: [
        Ability(Trigger.deploy, [
          for (final s in [Allegiance.enemy, Allegiance.ally])
            Effect(
              EffectType.damage,
              selector: Selector(Target.manual, side: s),
            ),
        ]),
      ],
    );
    expect(d.copyWith(card: card).inspect(base).single.code, 'target.conflict');
    for (final c in base.rules.cards.values) {
      ink.card(c);
    }
    for (final e in EffectType.values) {
      for (final target in Target.values) {
        expect(
          ink.effect(
            Effect(
              e,
              trait: Trait.guard,
              token: 'tide.sailor',
              selector: Selector(target),
            ),
          ),
          isNotEmpty,
        );
      }
    }
    for (final c in Predicate.values) {
      expect(
        ink.condition(Check(c, kind: CardKind.tank, trait: Trait.guard)),
        isNotEmpty,
      );
    }
  });
}
