import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:lscards/state/workbench.dart';
import 'package:test/test.dart';

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final mod = base.newMod(
    const ModProfile(id: 'dawn', title: '海上晨光'),
    const FactionProfile(
      id: 'cape',
      title: '晨光卫队',
      color: 0xeaa558,
      headquarters: '曙光港',
    ),
    template: 'tide',
  );

  CardDraft fromBase(String id, {KPack? target, String faction = 'cape'}) =>
      CardDraft.fromTemplate(
        source: base,
        id: id,
        target: target ?? mod,
        faction: faction,
        builtIn: true,
        title: '复制的卡牌',
      );

  test('海岬情报站示例可从单卡文件导入，部署时先侦察再补牌', () async {
    final code = File('docs/examples/intel-post.lscard').readAsStringSync();
    final unit = CardDraft.fromCode(
      code,
      pack: mod,
      base: base,
    ).forFaction(mod, 'cape');
    expect(unit.title, '海岬情报站');
    expect(unit.automatic, isTrue);
    expect(unit.inspect(mod), isEmpty);
    expect(unit.card.abilities.map((a) => a.effects.single.type), [
      EffectType.intel,
      EffectType.draw,
    ]);
    final pack = unit.apply(mod, unit.text);
    expect(pack.artwork(unit.card.id), base.artwork('tide.listener'));
    final game = sandbox(pack, unit.card.id, base).session;
    addTearDown(game.close);
    final before = game.view!;
    expect(before.opponent.revealed, isEmpty);
    expect((await game.submit(const Play(0, slot: 0))).accepted, isTrue);
    expect(game.view!.opponent.revealed, hasLength(1));
    expect(game.view!.hand, hasLength(before.hand.length));
    expect(game.view!.me.credits, before.me.credits - 2);
  });

  test(
    'template is an isolated draft until saved and round-trips with its art',
    () {
      const id = 'tide.listener';
      final draft = fromBase(id);
      expect(draft.card.id, 'custom.1');
      expect(draft.card.faction, 'cape');
      expect(draft.automatic, isTrue);
      expect(draft.card.abilities.single.effects.single.type, EffectType.intel);
      expect(draft.image, same(base.artwork(id)));
      expect(draft.look.index, base.style(id).index);
      expect(draft.inspect(mod), isEmpty);
      expect(mod.files['assets/art/${draft.look.art}'], isNull);
      final saved = KPack.decode(draft.apply(mod, '部署 · 情报 1。').encode());
      expect(saved.artwork('custom.1'), base.artwork(id));
      expect(saved.rules['custom.1'].toJson(), draft.card.toJson());
      expect(saved.rules.cards.containsKey(id), isFalse);
      expect(mod.rules.cards.keys, ['cape.hq']);
      expect(base.rules[id].faction, 'tide');

      final local = draft
          .copyWith(automatic: false, text: '保持原样。')
          .apply(saved, '');
      final again = CardDraft.fromTemplate(
        source: local,
        id: draft.card.id,
        target: local,
        faction: 'cape',
        builtIn: false,
        title: '另一张',
      );
      expect(again.card.id, 'custom.2');
      expect(again.image, isNull);
      expect(again.automatic, isFalse);
      expect(again.text, '保持原样。');
    },
  );

  test(
    'only compatible templates are offered, including for ally factions',
    () {
      for (final id in ['tide.hq', 'tide.sailor', 'tide.marines']) {
        expect(CardDraft.canUseTemplate(mod, base.rules[id]), isFalse);
        expect(() => fromBase(id), throwsFormatException);
      }
      expect(
        CardDraft.canUseTemplate(base, base.rules['tide.marines']),
        isTrue,
      );
      final allies = mod.addFaction(
        const FactionProfile(id: 'port', title: '南港水兵', color: 0x80b5e8),
        source: base,
        template: 'ridge',
      );
      final copy = fromBase('ember.titan', target: allies, faction: 'port');
      expect(copy.card.rarity, Rarity.special);
      expect(copy.inspect(allies).where((d) => d.isError), isEmpty);
    },
  );

  test(
    'art reuse preserves filters, isolates name collisions, supports undo',
    () {
      const id = 'tide.listener';
      final path = 'assets/art/${base.style(id).art}';
      final local = mod.change({path: mod.artwork('cape.hq')});
      final initial = CardDraft.newUnit(local, '新卡');
      final draft = initial
          .copyWith(
            look: initial.look.copyWith(foil: true, ink: .3, vignette: .4),
          )
          .reuseArtwork(local, base, id);
      expect(draft.look.art, startsWith('custom-'));
      expect(draft.look.foil, isTrue);
      expect(draft.look.ink, .3);
      expect(draft.look.vignette, .4);
      final saved = draft.apply(local, '');
      expect(saved.files[path], mod.artwork('cape.hq'));
      expect(saved.artwork(draft.card.id), base.artwork(id));
      final bench = Workbench.newCard(base, draft);
      for (final entry in ['tide.guard', 'tide.scout']) {
        bench.change(bench.current.reuseArtwork(base, base, entry));
        expect(bench.current.image, isNull);
        expect(bench.current.look.index, base.style(entry).index);
      }
      bench.undo();
      expect(bench.current.look.index, base.style('tide.guard').index);
      bench.undo();
      expect(bench.current, same(draft));
    },
  );

  test(
    'default effects track card type, custom effects survive type changes',
    () {
      final order = CardDraft.newUnit(mod, '临时命令').kind(CardKind.order);
      final counter = order.kind(CardKind.counter);
      expect(counter.card.abilities.single.trigger, Trigger.enemyPlay);
      expect(counter.inspect(mod), isEmpty);
      expect(
        counter.kind(CardKind.order).card.abilities.single.trigger,
        Trigger.deploy,
      );
      expect(counter.kind(CardKind.tank).card.abilities, isEmpty);
      final saved = CardDraft.fromCode(order.share(mod, base));
      expect(
        saved.kind(CardKind.infantry).card.abilities.single.toJson(),
        order.card.abilities.single.toJson(),
      );
      final edited = order.copyWith(
        card: order.card.copyWith(
          abilities: [
            Ability(Trigger.deploy, [const Effect(EffectType.draw)]),
          ],
        ),
      );
      expect(
        edited
            .kind(CardKind.infantry)
            .card
            .abilities
            .single
            .effects
            .single
            .type,
        EffectType.draw,
      );
    },
  );

  test('live diagnostics reuse rule checks only for cosmetic changes', () {
    final b = Workbench.newCard(mod, CardDraft.newUnit(mod, '草稿'));
    final checked = b.diagnostics;
    expect(checked, isEmpty);
    b.change(
      b.current.copyWith(title: '新名称', look: b.current.look.copyWith(zoom: 2)),
    );
    expect(b.diagnostics, same(checked));
    b.change(b.current.copyWith(title: '  '));
    expect(b.diagnostics.single.code, 'name.invalid');
    b.change(
      b.current.copyWith(title: '修改', automatic: false, text: '长' * 2049),
    );
    expect(b.diagnostics.single.code, 'description.long');
    b.change(b.current.copyWith(automatic: true));
    expect(b.diagnostics, isEmpty);
    b.change(b.current.copyWith(card: b.current.card.copyWith(cost: -1)));
    expect(b.diagnostics.single.code, 'cost.range');
    b.undo();
    expect(b.diagnostics, isEmpty);
  });
}
