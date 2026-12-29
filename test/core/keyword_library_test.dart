import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/share_code.dart';
import 'package:lscards/state/rule_lab.dart';
import 'package:lscards/state/workbench.dart';
import 'package:test/test.dart';

import '../../tool/test_archives.dart' show testArchive;

void main() {
  final stock = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final blank = stock.newMod(
    const ModProfile(
      id: 'relay',
      title: '潮线电台',
      author: '工坊',
      version: '1',
      summary: '',
    ),
    const FactionProfile(
      id: 'beacon',
      title: '岬灯',
      color: 0x115689,
      headquarters: '泊位',
    ),
    template: 'tide',
  );
  final light = ScriptKeyword(
    id: 'light',
    name: '信标',
    description: '照明 {n} 次。',
    maxStacks: 4,
    source: '''on deploy {
  add(me, "潮汐", level);
  if count(others, "帆") > 0 { draw(me, 1); }
}''',
  );
  final sail = ScriptKeyword(
    id: '帆',
    name: '风帆',
    source: 'on signal("返航") { if has(self,"light") { heal(self,1); } }',
  );
  final unrelated = ScriptKeyword(id: '别处', name: '敌港');
  final library = [light, sail, unrelated];
  final draft = CardDraft.newUnit(blank, '点灯船').copyWith(definitions: library);
  final model = draft
      .copyWith(
        card: draft.card.withKeyword('light', 2),
        text: '召回一支舰队。',
        automatic: false,
      )
      .withProgram('on deploy { set(self, "灯数", stacks(self, "light")); }');
  final first = model.apply(blank, '');
  final linked = model
      .withId('beacon.two')
      .copyWith(title: '引航员')
      .apply(first, '');
  final id = model.card.id;

  test('共享定义进规则哈希、联机组合与存档，旧包保持格式和独立性', () {
    expect(stock.manifest['engine'], 1);
    expect(blank.manifest['engine'], 1);
    expect(blank.files.containsKey('rules/keywords.json'), isFalse);
    final next = KPack.decode(linked.encode());
    expect(next.manifest['engine'], 2);
    expect(next.rulesHash, linked.rulesHash);
    expect(next.rules.keywords.keys, ['light', '帆', '别处']);
    final overlay = stock.withMod(next);
    expect(overlay.rules[id].script, model.card.script);
    expect(overlay.rules.keywords['light']!.source, light.source);
    expect(
      overlay.rules.cards.length,
      stock.rules.cards.length + next.rules.cards.length,
    );
    expect(stock.rules.keywords.containsKey('light'), isFalse);
    expect(blank.rules.keywords, isEmpty);
    for (final change in [
      next.withKeywords([
        light.copyWith(source: 'on deploy { draw(me,1); }'),
        sail,
        unrelated,
      ]),
      CardDraft.load(
        next,
        id,
      ).withProgram('on deploy { draw(me,1); }').apply(next, ''),
    ]) {
      expect(change.rulesHash, isNot(next.rulesHash));
      expect(stock.withMod(change).rulesHash, isNot(overlay.rulesHash));
    }
  });

  test('显示名在引用处实时解析，脚本编号保持稳定，草稿不反复拼接词条', () {
    final next = linked.withKeywords([
      light.copyWith(name: '灯塔'),
      sail,
      unrelated,
    ]);
    expect(next.rules.usesOf('light').cards.map((c) => c.id), [
      id,
      'beacon.two',
    ]);
    expect(next.rules.usesOf('light').keywords.single.id, '帆');
    expect(next.rules.affectedBy('帆').length, 2);
    expect(next.rules.affectedBy('别处'), isEmpty);
    for (final c in [id, 'beacon.two']) {
      expect(next.description(c), '灯塔 2\n召回一支舰队。');
      expect(linked.description(c), '信标 2\n召回一支舰队。');
      expect(next.rules[c].script, model.card.script);
      final loaded = CardDraft.load(next, c);
      expect(loaded.text, model.text);
      expect(loaded.apply(next, '').description(c), next.description(c));
      expect(loaded.apply(next, '').rulesHash, next.rulesHash);
    }
    expect(next.rules.keywords['light']!.explain(2), '照明 2 次。');
    expect(
      trialMarks(next.rules[id], rules: next.rules),
      containsAll(['灯数', '潮汐']),
    );
    expect(next.withKeywords([light, sail]).rules.keywords.length, 2);
    expect(() => next.withKeywords([light]), throwsFormatException);
    expect(() => next.withKeywords([sail]), throwsFormatException);
    expect(
      () => next.withKeywords([light.copyWith(maxStacks: 1), sail]),
      throwsFormatException,
    );
    expect(
      () => next.withKeywords([
        light.copyWith(source: 'on enemyPlay { cancel(); }'),
        sail,
      ]),
      throwsFormatException,
    );
  });

  test('单卡分享携带传递依赖与循环引用，拒绝冲突、夹带无关程序及旧前缀伪装', () {
    final code = model.share(blank, stock);
    expect(code, startsWith('LSC2.'));
    final imported = CardDraft.fromCode(code, pack: blank, base: stock);
    expect(imported.definitions!.map((k) => k.id), ['light', '帆']);
    expect(imported.inspect(blank).where((d) => d.isError), isEmpty);
    expect(imported.apply(blank, '').description(id), first.description(id));
    expect(CardDraft.fromCode(code, pack: linked).definitions!.length, 3);
    final conflict = blank.withKeywords([light.copyWith(source: '')]);
    expect(
      () => CardDraft.fromCode(code, pack: conflict),
      throwsFormatException,
    );
    expect(conflict.rules.keywords['light']!.source, isEmpty);
    final json = expandCode('LSC2', code);
    final tampered = compressCode('LSC2', {
      ...json,
      'keywords': [...json['keywords'] as List, unrelated.toJson()],
    });
    expect(
      () => CardDraft.fromCode(tampered, pack: blank),
      throwsFormatException,
    );
    expect(
      () => CardDraft.fromCode(code.replaceFirst('LSC2', 'LSC1'), pack: blank),
      throwsFormatException,
    );
    final previous = CardDraft.newUnit(blank, '帆船').share(blank, stock);
    expect(previous, startsWith('LSC1.'));
    expect(CardDraft.fromCode(previous).card.script, isEmpty);
  });

  test('改词条会使缓存失效，卡与词条同时撤销、重做和保存', () {
    final bench = Workbench.open(linked, id);
    expect(bench.diagnostics.where((d) => d.isError), isEmpty);
    bench.change(bench.current.copyWith(definitions: [sail]));
    expect(bench.diagnostics.map((d) => d.code), contains('keyword.missing'));
    expect(() => bench.apply(''), throwsFormatException);
    bench.undo();
    expect(bench.dirty, isFalse);
    expect(bench.diagnostics.where((d) => d.isError), isEmpty);
    bench.redo();
    expect(bench.diagnostics.any((d) => d.isError), isTrue);
    bench.change(bench.current.copyWith(definitions: library));
    expect(bench.apply('').rulesHash, linked.rulesHash);
    expect(bench.pack.rulesHash, linked.rulesHash);
  });

  test('脚本可单独驱动指令与反制，切换类型自动插入的示例被移除', () {
    for (final kind in [CardKind.order, CardKind.counter]) {
      final c = draft.kind(kind);
      expect(c.hasStarter, isTrue);
      final script = kind == CardKind.order
          ? 'on deploy { draw(me,2); }'
          : 'on enemyPlay { cancel(); }';
      final next = c.withProgram(script);
      expect(next.card.abilities, isEmpty);
      expect(next.apply(blank, '').rules[id].script, script);
      expect(
        next.withProgram('').inspect(blank).map((d) => d.code),
        contains('spell.empty'),
      );
    }
  });

  test('脚本非法引用、保留词条名、重复绑定和无效层数都不能写入卡包', () {
    for (final invalid in [
      ScriptKeyword(id: 'guard', name: '盾'),
      ScriptKeyword(id: 'trait', name: '守护'),
      ScriptKeyword(id: 'duplicate', name: '信标'),
      ScriptKeyword(id: 'res', name: '抵抗'),
      ScriptKeyword(id: 'a space', name: '坏编号'),
      ScriptKeyword(id: 'a', name: '坏层数', maxStacks: 100),
      ScriptKeyword(id: 'a', name: '坏句法', source: 'on deploy { … }'),
      ScriptKeyword(
        id: 'a',
        name: '坏引用',
        source: 'on deploy { summon(me,"missing"); }',
      ),
    ]) {
      expect(
        () => blank.withKeywords([...library, invalid]),
        throwsFormatException,
        reason: invalid.name,
      );
    }
    for (final invalid in [
      model.card.copyWith(script: 'on deploy { draw(me, false); }'),
      model.card.copyWith(script: 'on deploy { create(me,"missing"); }'),
      model.card.copyWith(script: 'on deploy { grant(self,"missing"); }'),
      model.card.copyWith(keywords: {'light': -1}),
      model.card.copyWith(keywords: {'resistance': 2}),
      model.card.copyWith(keywords: {'light': 0}),
    ]) {
      expect(
        () => model.copyWith(card: invalid).apply(blank, ''),
        throwsFormatException,
      );
    }
  });

  test('自引用在另存时只替换卡牌参数，不碰同名计数和注释', () {
    final c = draft.withProgram('''// $id
on deploy {
  add(self, "$id", 1);
  create(me, "$id");
  shuffleIn(foe, "$id");
}''');
    final copy = c.withId("beacon.another");
    expect(copy.card.program.cards, ['beacon.another', 'beacon.another']);
    expect(copy.card.program.counters, [id]);
    expect(copy.card.script, startsWith('// $id'));
    expect(
      copy.apply(blank, '').rules['beacon.another'].script,
      copy.card.script,
    );
  });

  test('独立旧扩展包隐式抵抗可直接编辑，升级后不再依赖硬编码卡牌文字', () {
    final old = KPack.decode(testArchive('mods/china.kpack').readAsBytesSync());
    expect(old.manifest['engine'], 1);
    expect(old.rules.keywords['resistance']!.name, '抵抗');
    final k = old.rules.keywords['resistance']!.copyWith(
      name: '同舟',
      description: '入场获得 {n} 防御。',
      source: 'on entry { return level; }',
    );
    final modified = old.withKeywords([k]);
    expect(modified.manifest['engine'], 2);
    expect(modified.description('china.cadre'), contains('同舟'));
    expect(modified.description('china.cadre'), isNot(contains('抵抗')));
    expect(old.description('china.cadre'), contains('抵抗'));
    expect(modified.rules.usesOf('resistance').cards, isNotEmpty);
    expect(modified.rules['china.cadre'].resistance, 3);
    final touched = modified.rules
        .affectedBy('resistance')
        .map((c) => c.id)
        .toSet();
    for (final c in old.rules.cards.values) {
      if (old.description(c.id).contains('抵抗')) {
        expect(touched, contains(c.id), reason: c.id);
        expect(modified.description(c.id), isNot(contains('抵抗')), reason: c.id);
        expect(modified.description(c.id), contains('同舟'), reason: c.id);
      }
    }
    final rebinding = modified.withKeywords(
      [k],
      bindings: {
        'china.cadre': modified.rules['china.cadre'].withKeyword(
          'resistance',
          2,
        ),
        'china.army50': modified.rules['china.army50'].withKeyword(
          'resistance',
          0,
        ),
        'china.division74': modified.rules['china.division74'].withKeyword(
          'resistance',
          0,
        ),
      },
    );
    expect(rebinding.description('china.cadre'), contains('烟幕，同舟 2，冲击'));
    expect(rebinding.description('china.army50'), '守护');
    expect(rebinding.description('china.division74'), startsWith('闪击'));
    expect(modified.description('china.cheer'), contains('同舟'));
    expect(modified.description('china.cadre'), contains('同舟 3'));
    expect(old.description('china.cadre'), contains('抵抗3'));
  });
}
