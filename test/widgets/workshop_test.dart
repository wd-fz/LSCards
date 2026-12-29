import 'package:flutter/rendering.dart' show RenderParagraph, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/field_print.dart';
import 'package:lscards/state/store.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';
import 'playthrough_test.dart' show issue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('工坊从空白牌配置隐蔽、协力、情报与控制，试牌后持久保存', (t) async {
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    final data = await GameResources.load(base, store);
    await mount(t, null, data: data, files: Exchange());
    await editCopy(t);
    await press(t, 'new-card');
    await enter(t, 'edit-title', '侦听中队');
    await press(t, 'trait-covert');
    await press(t, 'trait-cooperation');
    await press(t, 'choice-effects');
    await press(t, 'ability-add');
    await press(t, 'quick-custom');
    await press(t, 'effect-0-0');
    await press(t, 'effect-type');
    await press(t, 'effect-type-${EffectType.intel.index}');
    await press(t, 'effect-intel');
    await press(t, 'effect-intel-1');
    await press(t, 'apply-block');
    await press(t, 'ability-add');
    await press(t, 'quick-custom');
    await press(t, 'add-check-a1');
    await press(t, 'predicate');
    await press(t, 'predicate-${Predicate.knownCards.index}');
    await press(t, 'check-value');
    await press(t, 'check-value-2');
    await press(t, 'apply-block');
    await press(t, 'effect-1-0');
    await press(t, 'effect-type');
    await press(t, 'effect-type-${EffectType.control.index}');
    await press(t, 'apply-block');
    final printed = find.descendant(
      of: find.byType(FieldPrint),
      matching: find.textContaining('控制选定目标'),
    );
    expect(printed, findsOneWidget);
    expect(t.renderObject<RenderParagraph>(printed).didExceedMaxLines, isFalse);
    await capture(t, 'signals-editor');
    await press(t, 'sandbox');
    final game = t.widget<BattleScreen>(find.byType(BattleScreen)).session;
    expect(game.view!.opponent.revealed, isEmpty);
    final morale = game.view!.me.morale;
    await issue(t, const Play(0, slot: 0, target: 6));
    expect(game.view!.piece(9)!.has(Trait.covert), isTrue);
    expect(game.view!.opponent.revealed, hasLength(2));
    expect(game.view!.piece(6)!.owner, Side.a);
    expect(game.view!.piece(6)!.origin, Side.b);
    expect(game.view!.front, Side.a);
    expect(game.view!.me.morale, morale);
    await press(t, 'battle-menu');
    await press(t, 'save-card');
    final saved = currentPack(t);
    expect(saved.name('custom.1'), '侦听中队');
    final created = saved.rules['custom.1'];
    expect(created.traits, containsAll([Trait.covert, Trait.cooperation]));
    expect(created.abilities.first.effects.single.amount, 2);
    final chk =
        (created.abilities.last.condition as Group).children.single as Check;
    expect((chk.test, chk.value), (Predicate.knownCards, 2));
    expect(
      created.abilities.last.effects.single.selector.side,
      Allegiance.enemy,
    );
    final restored = await GameResources.load(
      base,
      store,
      repository: data.repository,
    );
    expect(restored.initial.pack.rulesHash, saved.rulesHash);
    expect(t.takeException(), isNull);
  });

  testWidgets('workshop diagnostics, trial and personal copies at 800x600', (
    t,
  ) async {
    final disk = Exchange();
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    final data = await GameResources.load(base, store);
    await mount(
      t,
      null,
      data: data,
      viewport: const Size(800, 600),
      files: disk,
    );
    await workshopFlow(t, disk);
    expect(data.repository.mods, hasLength(2));
  });

  testWidgets('new compound card, linter, drag, trial, export and import', (
    t,
  ) async {
    final disk = Exchange();
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    final data = await GameResources.load(base, store);
    await mount(t, null, data: data, files: disk);
    await workshopFlow(t, disk, screenshot: capture);
    await back(t);
    // The same local title identifies the imported row and the editing
    // destination. The original row must keep its own display name.
    final duplicate = find.textContaining('副本 2');
    expect(data.repository.mods, hasLength(2));
    for (final key in ['open-mod-0', 'mod-destination']) {
      expect(find.descendant(of: by(key), matching: duplicate), findsOneWidget);
    }
    expect(
      find.descendant(of: by('open-mod-1'), matching: duplicate),
      findsNothing,
    );
    final recovered = await GameResources.load(
      base,
      store,
      repository: data.repository,
    );
    expect(recovered.initial.pack.name('custom.1'), '海峡联络队');
  });
}
