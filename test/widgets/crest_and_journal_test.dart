import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/battle/status.dart';
import 'package:lscards/ui/cards/faction_mark.dart';
import 'package:lscards/ui/editor/properties.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'battle_test.dart' show table;
import 'harness.dart';

Future<void> _checkCrest(WidgetTester t) async {
  final image = find
      .descendant(of: by('crest-faction'), matching: find.byType(Image))
      .first;
  final icon = t.widget<Image>(image);
  final context = t.element(image);
  await t.runAsync(() => precacheImage(icon.image, context));
  await t.pumpAndSettle();
  final displayed = find.descendant(of: image, matching: find.byType(RawImage));
  expect(t.widget<RawImage>(displayed).image?.width, 256);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  testWidgets('直接从工坊开卡，首次保存前不写入项目', (t) async {
    final data = await boot(t, viewport: const Size(390, 844));
    expect(find.text('LSCards'), findsOneWidget);
    await press(t, 'home-editor');
    await capture(t, 'shortcuts-phone');
    await press(t, 'quick-card');
    expect(find.byType(CardProperties), findsOneWidget);
    expect(data.repository.mods, isEmpty);
    await enter(t, 'edit-title', '试航');
    await press(t, 'save-card');
    final entry = data.repository.mods.single;
    expect((await data.repository.open(entry.slot)).name('custom.1'), '试航');
    expect(data.repository.activeSlot, isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('自建阵营徽章跟随阵营，改色、重新载入与重置互相独立', (t) async {
    final files = Exchange()
      ..artwork = File('web/icons/Icon-512.png').readAsBytesSync();
    final data = await GameResources.load(base, MemoryStore());
    final repo = data.repository;
    await mount(t, null, data: data, files: files);
    await capture(t, 'lscards-home');
    await press(t, 'home-editor');
    await press(t, 'quick-faction');
    expect(by('mod-name'), findsNothing);
    expect(by('mod-kit'), findsNothing);
    await enter(t, 'mod-nation', '航标队');
    await reveal(t, 'mod-icon-pick');
    // Decoding uses the real engine clock. Wait for its state change before
    // settling the animated progress indicator on the test clock.
    await t.runAsync(() => t.tap(by('mod-icon-pick')));
    await t.pump();
    for (var n = 0; n < 100 && by('mod-icon-reset').evaluate().isEmpty; n++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    expect(by('mod-icon-reset'), findsOneWidget);
    await t.pumpAndSettle();
    await _checkCrest(t);
    await capture(t, 'crest-form');
    await press(t, 'mod-submit');
    final slot = repo.mods.single.slot;
    final first = await repo.open(slot);
    final png = first.factionIcon('faction')!;
    expect(ByteData.sublistView(png).getUint32(16), 256);
    expect(first.rules.cards, hasLength(1));
    final copy = KPack.decode(first.encode());
    expect(copy.factionIcon('faction'), png);
    final other = copy.addFaction(
      const FactionProfile(id: 'other', title: '灯塔站', color: 0x65dec2),
      source: base,
      template: 'ridge',
    );
    expect(other.style('other').color, other.style('faction').color);
    expect(other.factionIcon('other'), isNull);
    final both = other.withFactionIcon('other', png);
    expect(both.rulesHash, other.rulesHash);
    expect(both.cosmeticHash, isNot(other.cosmeticHash));
    expect(both.withoutFaction('other').factionIcon('other'), isNull);
    await press(t, 'mod-edit-faction');
    await press(t, 'mod-color-3');
    await press(t, 'mod-submit');
    expect((await repo.open(slot)).factionIcon('faction'), png);
    await back(t);
    await press(t, 'quick-card');
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is FactionMark &&
            w.faction == 'faction' &&
            w.pack.factionIcon(w.faction) != null,
      ),
      findsWidgets,
    );
    await enter(t, 'edit-title', '堤岸哨兵');
    await press(t, 'save-card');
    expect(repo.mods, hasLength(1));
    expect((await repo.open(slot)).name('custom.1'), '堤岸哨兵');
    await _checkCrest(t);
    await capture(t, 'crest-card');
    await back(t);
    await press(t, 'open-mod-0');
    await press(t, 'mod-edit-faction');
    await press(t, 'mod-icon-reset');
    await press(t, 'mod-submit');
    expect((await repo.open(slot)).factionIcon('faction'), isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('指令和反制展示时第一次拖动、点击立即生效', (t) async {
    for (final counter in [false, true]) {
      final store = MemoryStore();
      await store.put('sound', 'off');
      final game = table();
      await mount(
        t,
        BattleScreen(session: game, pack: base, key: UniqueKey()),
        data: await GameResources.load(base, store),
      );
      await dragTo(t, 'hand-1', 'unit-3', settle: false);
      final face = by(
        counter ? 'showcase-reveal-ridge.jam' : 'showcase-order-tide.salvo',
      );
      for (var i = 0; i < 42 && face.evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 80));
      }
      expect(face, findsOneWidget);
      expect(game.view!.revision, 1);
      if (counter) {
        await t.tap(by('end-turn'));
        await t.pump();
        expect(game.view!.active, Side.b);
      } else {
        await dragTo(t, 'hand-0', 'cell-2-1', settle: false);
        await t.pump();
        expect(game.view!.piece(8)?.slot, 1);
      }
      expect(face, findsNothing);
      expect(game.view!.revision, 2);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('打出指令、反制亮牌、战报缩略牌与详情依次可见', (t) async {
    final store = MemoryStore();
    await store.put('sound', 'off');
    final game = table();
    await mount(
      t,
      BattleScreen(session: game, pack: base),
      data: await GameResources.load(base, store),
    );
    await dragTo(t, 'hand-1', 'unit-3', settle: false);
    for (final event in ['order-tide.salvo', 'reveal-ridge.jam']) {
      final face = by('showcase-$event');
      for (var i = 0; i < 36 && face.evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 80));
      }
      expect(face, findsOneWidget);
      await t.pump(const Duration(milliseconds: 550));
      await capture(t, event);
      await t.pump(
        Duration(milliseconds: event.startsWith('order') ? 1100 : 1250),
      );
      // The card leaves before impact, while the effect still plays.
      expect(face, findsNothing);
      expect(
        t.widget<BattleBoard>(find.byType(BattleBoard)).director.locked,
        isTrue,
      );
      await t.pump(const Duration(milliseconds: 200));
      expect(face, findsNothing);
    }
    await t.pumpAndSettle();
    await click(t, 'battle-log');
    expect(by('log-card-tide.salvo'), findsWidgets);
    expect(by('log-card-ridge.jam'), findsWidgets);
    await capture(t, 'journal-cards');
    await t.tap(by('log-card-ridge.jam').last);
    await t.pumpAndSettle();
    expect(by('inspect-dialog-ridge.jam'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('公开战报对暗置反制与尚未揭示的单位保密', (t) async {
    await mount(t, const Scaffold(body: SizedBox()));
    final game = table();
    final log = BattleJournal();
    log.append(t.element(find.byType(Scaffold)), base, game.view!, null, const [
      GameEvent(EventType.secretSet, side: Side.b),
      GameEvent(EventType.credits, side: Side.b, code: 'disarm'),
      GameEvent(EventType.deploy, side: Side.b, source: 99),
      GameEvent(
        EventType.unmask,
        side: Side.b,
        source: 99,
        cardId: 'ridge.guard',
      ),
    ], (s) => s.name);
    expect(log.records.first.cards, isEmpty);
    expect(log.records, hasLength(2));
    expect(log.records.first.type, EventType.deploy);
    expect(log.records.last.cards, ['ridge.guard']);
    await t.runAsync(game.close);
  });
}
