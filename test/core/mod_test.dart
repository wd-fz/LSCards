import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:test/test.dart';

const profile = ModProfile(
  id: 'dawn',
  title: '海上晨光',
  author: '小舟',
  version: '1.3',
  summary: '山海之间',
);
const mainNation = FactionProfile(
  id: 'cape',
  title: '晨光卫队',
  color: 0xeaa558,
  headquarters: '曙光港',
  theme: '阵地防御',
);
const partner = FactionProfile(id: 'port', title: '南港水兵', color: 0x80b5e8);

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final blank = base.newMod(profile, mainNation, template: 'tide');

  test(
    'self-contained blank mod owns a real editable HQ, no unrelated cards',
    () {
      final p = KPack.decode(blank.encode());
      expect(p.rules.factions.keys, ['cape']);
      expect(p.rules.cards.keys, ['cape.hq']);
      expect(p.rules['cape.hq'].health, 20);
      expect(p.name('cape.hq'), '曙光港');
      expect(p.style('cape').color, mainNation.color);
      expect(p.lookup('theme.cape'), '阵地防御');
      expect(p.artwork('cape.hq'), isNotEmpty);
      expect(p.artwork('dawn'), isNotEmpty);
      expect(ModProfile.read(p).summary, profile.summary);
      expect(ModProfile.read(p).author, profile.author);
      expect(p.files['assets/presets.json'], isNull);
      expect(p.rules.mainFactions.single.id, 'cape');
      expect(sandbox(p, 'cape.hq', base).session.view!.me.faction, 'cape');
    },
  );

  test('importing a card into a compact mod stages the built-in atlas without changing the receiver', () {
    final p = blank.addFaction(partner, source: base, template: 'ridge');
    const id = 'ember.titan';
    final sample = CardDraft.load(base, id);
    final code = sample.share(base, base);
    final path = 'assets/art/${sample.look.art}';
    expect(p.files[path], isNull);
    final incoming = CardDraft.fromCode(code, pack: p, base: base);
    expect(incoming.image, base.artwork(id));
    expect(incoming.look.index, sample.look.index);
    expect(incoming.forFaction(p, 'cape').card.rarity, Rarity.elite);
    final allied = incoming.forFaction(p, 'port');
    expect(allied.card.rarity, Rarity.special);
    expect(allied.inspect(p).where((i) => i.isError), isEmpty);
    final copy = KPack.decode(allied.apply(p, allied.text).encode());
    expect(copy.artwork(id), base.artwork(id));
    expect(copy.rules[id].faction, 'port');
    expect(copy.rules[id].rarity, Rarity.special);
    expect(p.files[path], isNull);
    expect(p.rules.cards.containsKey(id), isFalse);
    expect(CardDraft.fromCode(code, pack: copy, base: base).image, isNull);
    final unrelated = p.change({path: base.artwork('tide.hq')});
    final another = CardDraft.fromCode(
      code,
      pack: unrelated,
      base: base,
    ).forFaction(unrelated, 'cape');
    expect(another.look.art, startsWith('custom-'));
    final fitted = another.apply(unrelated, another.text);
    expect(fitted.files[path], base.artwork('tide.hq'));
    expect(fitted.artwork(id), base.artwork(id));
    expect(
      () => CardDraft.load(base, 'tide.hq').forFaction(p, 'port'),
      throwsFormatException,
    );
  });

  for (final template in base.rules.mainFactions) {
    test(
      '${template.id} starter makes a legal 39 card deck with art and no external references',
      () {
        final mod = base.newMod(
          profile,
          mainNation,
          template: template.id,
          starter: true,
        );
        final p = KPack.decode(mod.encode());
        expect(p.rules.cards.length, 11);
        final d = Deck.starter(p.rules, 'cape', '自定义');
        expect(d.inspect(p.rules), isEmpty);
        expect(d.cards.length, deckSize);
        for (final card in p.rules.cards.values) {
          expect(card.faction, 'cape');
          expect(p.name(card.id), isNot(card.id));
          expect(p.artwork(card.id), isNotNull);
        }
        expect(base.rules.factions.containsKey('cape'), isFalse);
      },
    );
  }

  test(
    'main + ally preserve deck limits, faction-specific card edits and trial',
    () async {
      final first = base.newMod(
        profile,
        mainNation,
        template: 'pine',
        starter: true,
      );
      final p = first.addFaction(
        partner,
        source: base,
        template: 'tide',
        starter: true,
      );
      final d = Deck('联军', 'cape', [], ally: 'port').fill(p.rules);
      d.validate(p.rules);
      expect(d.alliedCount(p.rules), 12);
      expect(p.rules.primary('cape').hq, 'cape.hq');
      expect(p.rules.factions['port']!.hq, isEmpty);
      expect(() => p.rules.primary('port'), throwsFormatException);
      final draft = CardDraft.newUnit(p, '新水兵', faction: 'port');
      final next = draft.apply(p, '');
      expect(next.rules[draft.card.id].faction, 'port');
      final trial = sandbox(next, draft.card.id, base).session;
      expect(trial.view!.hand.first, draft.card.id);
      await trial.close();
      final after = next.withoutFaction('port');
      expect(after.rulesHash, first.rulesHash);
      expect(after.rules.cards.containsKey(draft.card.id), isFalse);
      expect(after.name('port'), 'port');
      expect(after.name(draft.card.id), draft.card.id);
      expect(after.artwork('cape.hq'), isNotNull);
    },
  );

  test(
    'cosmetic changes never rewrite rules and a copied edition keeps its cover',
    () {
      final p = base.withProfile(profile);
      expect(p.id, profile.id);
      expect(p.name(p.id), profile.title);
      expect(p.rulesHash, base.rulesHash);
      expect(p.artwork(p.id), base.artwork(base.id));
      expect(p.cosmeticHash, isNot(base.cosmeticHash));
      final changed = p.editFaction(
        const FactionProfile(
          id: 'tide',
          title: '蓝海',
          color: 0xaefacb,
          headquarters: '临海府',
          theme: '协同',
        ),
      );
      expect(changed.rulesHash, base.rulesHash);
      expect(changed.name('tide.hq'), '临海府');
      expect(changed.style('tide').color, 0xaefacb);
      expect(changed.lookup('theme.tide'), '协同');
      expect(changed.lookup('artTheme.tide'), '复古海岸防卫');
      expect(
        () => changed.withoutFaction('tide'),
        throwsA(ModIssue.referenced),
      );
      final detached = changed.withoutCard('frost.outcast');
      expect(detached.withoutFaction('tide').lookup('artTheme.tide'), isNull);
      expect(changed.artwork('tide'), base.artwork('tide'));
      expect(base.name('tide'), isNot('蓝海'));
    },
  );

  test(
    'reject duplicate ids, names, paths, missing HQ and removing the last main',
    () {
      KPack add(String id, String title) => blank.addFaction(
        FactionProfile(id: id, title: title, color: 0xabcdef),
        source: base,
        template: 'tide',
      );
      for (final id in ['cape', 'cape.hq', 'dawn']) {
        expect(() => add(id, '新军'), throwsA(ModIssue.duplicateId));
      }
      for (final id in ['a..b', 'a/evil', '0', '']) {
        expect(() => add(id, '新军'), throwsA(ModIssue.id));
      }
      expect(() => add('ice', ' '), throwsA(ModIssue.title));
      expect(() => add('ice', ' 晨光卫队 '), throwsA(ModIssue.duplicateTitle));
      expect(
        () => blank.withoutFaction('cape'),
        throwsA(ModIssue.mainRequired),
      );
      expect(
        () => base.newMod(profile, partner, template: 'ridge'),
        throwsA(ModIssue.mainRequired),
      );
      expect(
        () => blank.editFaction(
          const FactionProfile(id: 'cape', title: '岸', color: 2),
        ),
        throwsA(ModIssue.role),
      );
      expect(
        () => blank.withProfile(const ModProfile(id: 'cape', title: '同名')),
        throwsA(ModIssue.duplicateId),
      );
    },
  );

  test('reject deleting a faction if a remaining faction summons one of its tokens', () {
    var p = blank.addFaction(partner, source: base, template: 'tide');
    final token = CardDef(
      id: 'aid',
      faction: 'port',
      kind: CardKind.infantry,
      token: true,
      health: 1,
    );
    final caller = CardDef(
      id: 'call',
      faction: 'cape',
      kind: CardKind.order,
      cost: 1,
      abilities: [
        Ability(Trigger.deploy, [
          const Effect(EffectType.summon, token: 'aid'),
        ]),
      ],
    );
    for (final card in [token, caller]) {
      p = p.withCard(
        card,
        title: card.id,
        text: '',
        appearance: const Appearance(),
      );
    }
    expect(() => p.withoutFaction('port'), throwsA(ModIssue.referenced));
    expect(p.withoutCard('call').withoutFaction('port').rules.cards.length, 1);
  });
}
