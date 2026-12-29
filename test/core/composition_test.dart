import 'dart:io';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:test/test.dart';

import '../../tool/test_archives.dart' show testArchive;

void main() {
  KPack read(String path) => KPack.decode(
    (path.startsWith('assets/') ? File(path) : testArchive(path))
        .readAsBytesSync(),
  );
  final base = read('assets/harbor.kpack');
  final china = read('mods/china.kpack');
  final japan = read('mods/japan.kpack');
  final combinedMod = read('mods/deepshawn.kpack');
  final both = base.withMod(combinedMod).restoredCatalog!;
  final cape = read('docs/examples/cape-defense.kpack');

  test('只载入基础包时不包含附加阵营、图集、预组和训练', () async {
    expect(base.rules.factions, hasLength(10));
    expect(base.rules.cards, hasLength(407));
    expect(base.rules.cards.values.where((c) => c.collectible), hasLength(390));
    expect(base.rules.cards.containsKey('china.yamamoto'), isFalse);
    for (final pack in [china, japan]) {
      for (final c in pack.rules.cards.values) {
        expect(base.rules.cards.containsKey(c.id), isFalse);
        expect(base.lookup('name.${c.id}'), isNull);
        expect(
          base.files.containsKey('assets/art/${pack.style(c.id).art}'),
          isFalse,
        );
      }
    }
    expect(presets(base, strict: true), hasLength(5));
    expect(await TrainingLesson.load(base, MemoryStore()), hasLength(28));
  });

  test('两国可分别启用，按所属国编入山本五十六，合用时还原 1.12 排序和回放', () async {
    final cn = base.withMod(china);
    final jp = base.withMod(japan);
    expect(base.networkRulesHash, base.rulesHash);
    expect(jp.networkRulesHash, jp.rulesHash);
    expect(cn.networkRulesHash, isNot(cn.rulesHash));
    expect(both.networkRulesHash, isNot(both.rulesHash));
    expect(china.networkRulesHash, isNot(china.rulesHash));
    expect(combinedMod.networkRulesHash, isNot(combinedMod.rulesHash));
    expect(japan.networkRulesHash, japan.rulesHash);
    for (final p in [china, cn, combinedMod, both]) {
      expect(p.description('china.pk36'), contains('-2/-2 后防御大于 0'));
    }
    final originalLocale = cn.locales['zh_CN']!['text.china.pk36'];
    expect(originalLocale, contains('将−2−2的复制加入手牌'));
    final custom = cn.change({
      'locale/zh_CN.json': jsonBytes({
        ...cn.locales['zh_CN']!,
        'text.china.pk36': '自定义说明',
      }),
    });
    expect(custom.description('china.pk36'), '自定义说明');
    expect(custom.rulesHash, cn.rulesHash);
    expect(custom.networkRulesHash, cn.networkRulesHash);
    expect(cn.rules.cards, hasLength(556));
    expect(cn.rules.cards.containsKey('china.yamamoto'), isFalse);
    expect(cn.rules.factions.containsKey('japan'), isFalse);
    expect(cn.rules['china.sabre'].maneuver, Maneuver.sabreChoice);
    expect(jp.rules.factions.containsKey('china'), isFalse);
    expect(jp.rules.cards, hasLength(455));
    expect(jp.rules['china.yamamoto'].faction, 'japan');
    expect(presets(cn, strict: true), hasLength(8));
    expect(presets(jp, strict: true), hasLength(7));
    expect(await TrainingLesson.load(cn, MemoryStore()), hasLength(29));
    expect(await TrainingLesson.load(jp, MemoryStore()), hasLength(28));
    expect(await TrainingLesson.load(both, MemoryStore()), hasLength(31));
    expect(
      both.rulesHash,
      '33f116f323b1ae08565a67aa9751728035531222e359bb061b006aa50ebfbe28',
    );
    expect(both.beforeManuscript!.rulesHash, base.rulesHash);
    expect(
      both.withMod(cape).rules.cards.keys,
      containsAll(both.rules.cards.keys),
    );
    expect(presets(both.withMod(cape), strict: true), hasLength(10));
  });

  test('独立模组与内置牌共存，旧模组对局仍按当时的规则核验', () {
    final combined = base.withMod(cape);
    expect(
      combined.rules.cards.keys,
      containsAll([...base.rules.cards.keys, ...cape.rules.cards.keys]),
    );
    expect(
      combined.rules.factions.keys,
      containsAll([...base.rules.factions.keys, ...cape.rules.factions.keys]),
    );
    expect(combined.rulesForLog(cape.rulesHash), same(cape));
    expect(combined.artwork('tide.scout'), same(base.artwork('tide.scout')));
    expect(combined.name('faction.hq'), '晨光港');
    expect(combined.name('tide.scout'), base.name('tide.scout'));
    expect(presets(combined, strict: true), hasLength(5));
    expect(cape.rules.cards.containsKey('tide.scout'), isFalse);
    expect(base.rules.cards.containsKey('faction.hq'), isFalse);
  });

  test('不同图集同名时不会改写内置图，模组改牌可以按编号覆盖', () {
    final style = base.style('tide.scout');
    final custom = cape.withCard(
      cape.rules['faction.hq'],
      title: '晨光港',
      text: '',
      appearance: style,
      image: Uint8List.fromList([1, 2, 3]),
    );
    final merged = base.withMod(custom);
    expect(merged.artwork('faction.hq'), [1, 2, 3]);
    expect(merged.artwork('tide.scout'), same(base.artwork('tide.scout')));
    final changed = base.withCard(
      base.rules['tide.scout'].copyWith(attack: 6),
      title: '海岸侦察队',
      text: '',
      appearance: style,
    );
    final edited = base.withMod(changed);
    expect(edited.rules.cards, hasLength(407));
    expect(edited.rules['tide.scout'].attack, 6);
    expect(edited.name('tide.scout'), '海岸侦察队');
    expect(base.rules['tide.scout'].attack, isNot(6));
  });

  test('独立模组不能借用内置卡号、译文、音效和预组名覆盖原件', () {
    final id = base.rules['tide.scout'].id;
    final overwrite = cape.withCard(
      cape.rules.cards.values.firstWhere((c) => c.collectible).copyWith(id: id),
      title: '同编号',
      text: '',
      appearance: base.style(id),
    );
    expect(() => base.withMod(overwrite), throwsA(ModIssue.stockConflict));
    final sfx = base.files.keys.firstWhere((k) => k.startsWith('assets/sfx/'));
    final injected = cape.change({
      'locale/zh_CN.json': jsonBytes({
        ...cape.locales['zh_CN']!,
        'name.tide.scout': '错误名称',
      }),
      'assets/presets.json': jsonBytes([
        {'name': 'starter.tide', 'faction': 'faction'},
      ]),
      sfx: Uint8List(2),
    });
    final combined = base.withMod(injected);
    expect(combined.name(id), base.name(id));
    expect(combined.files[sfx], same(base.files[sfx]));
    expect(presets(combined, strict: true), hasLength(5));
  });

  test('合包只含中日两国，内置物料与训练互相隔离', () async {
    expect(
      combinedMod.rules.cards.keys,
      unorderedEquals([...china.rules.cards.keys, ...japan.rules.cards.keys]),
    );
    expect(combinedMod.rules.factions.keys, ['china', 'japan']);
    expect(
      combinedMod.rules.cards.values.where((c) => c.collectible),
      hasLength(177),
    );
    expect(ModProfile.read(combinedMod).author, 'DeepShawn');
    expect(base.files.containsKey('assets/japan.json'), isFalse);
    expect(base.files.containsKey('assets/manuscript.json'), isFalse);
    expect(base.lookup('mod.addons'), isNull);
    expect(base.lookup('training.liaison.title'), isNull);
    expect(
      base
          .withMod(combinedMod)
          .rulesForLog(both.beforeJapan!.rulesHash)
          .rulesHash,
      both.beforeJapan!.rulesHash,
    );
    final edited = combinedMod.change({'assets/training.json': Uint8List(1)});
    final active = base.withMod(edited);
    expect(active.restoredCatalog, isNull);
    expect(await TrainingLesson.load(active, MemoryStore()), hasLength(28));
    expect(
      base
          .withMod(
            both.withProfile(const ModProfile(id: 'copy', title: '旧版扩展副本')),
          )
          .rules
          .cards,
      hasLength(604),
    );
  });
}
