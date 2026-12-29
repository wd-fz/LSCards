import 'package:lscards/core/core.dart';
import 'package:lscards/pack/block_catalog.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  BlockCatalog catalog(ScriptBlocks doc, [CardKind? kind]) => BlockCatalog(
    doc: doc,
    book: e.rules,
    kind: kind,
    translate: (s) => s,
    cardName: (s) => s,
  );

  test('从空白积木生成全部事件、可用 API 和读写受限选项', () {
    final empty = ScriptBlocks.parse('');
    final all = catalog(empty);
    expect(
      all
          .headers()
          .where((c) => c.id.startsWith('on-'))
          .map((c) => c.block.value),
      unorderedEquals(ScriptApi.names),
    );
    for (final kind in CardKind.values) {
      expect(
        catalog(empty, kind).events,
        unorderedEquals(
          ScriptApi.names.where(
            (n) =>
                !ScriptApi.keywordEvents.contains(n) &&
                CardScript.allows(kind, n),
          ),
        ),
      );
    }
    final built = <String>{};
    for (final name in ScriptApi.names) {
      final head = all.event(name);
      final doc = empty.change(
        insert: head,
        slot: BlockSlot(empty.root, BlockPart.body, 0),
      );
      final gap = BlockSlot(head, BlockPart.body, 0);
      final c = catalog(doc);
      final actions = c.statements(gap).toList();
      expect(
        CardScript.compile(doc.source).problem,
        isNull,
        reason: doc.source,
      );
      if (ScriptApi.queries.contains(name)) {
        expect(actions.any((a) => a.id == 'call-damage'), isFalse);
        final ret = head.body.first.inputs.single;
        expect(
          c
              .values(doc.location(ret)!, all: true)
              .where((e) => e.id.startsWith('call-'))
              .every((e) => ScriptApi.functions[e.block.value]!.pure),
          isTrue,
        );
        if (name == 'entry') {
          expect(
            c.values(doc.location(ret)!, all: true).map((e) => e.id),
            isNot(contains('variable-turn')),
          );
        }
        continue;
      }
      for (final action in actions.where((a) => a.id.startsWith('call-'))) {
        final fn = action.block.inputs.single.value;
        if (!built.add(fn)) continue;
        final next = doc.change(insert: action.block, slot: gap);
        expect(
          CardScript.compile(next.source).problem,
          isNull,
          reason: next.source,
        );
      }
    }
    final doc = ScriptBlocks.parse('on deploy {let x = 1;}');
    final v = doc.declarations.first.body.first.inputs.single;
    final options = catalog(doc).values(doc.location(v)!, all: true).toList();
    for (final item in options) {
      final next = doc.replace(v, item.block);
      expect(
        CardScript.compile(next.source).problem,
        isNull,
        reason: '${item.id} · ${next.source}',
      );
      if (item.block.kind == BlockKind.call) built.add(item.block.value);
    }
    expect(built, unorderedEquals(ScriptApi.functions.keys));
    expect(
      options
          .where((o) => o.id.startsWith('variable-'))
          .map((o) => o.block.value),
      unorderedEquals(ScriptApi.variables.keys),
    );
    expect(
      options.where((o) => o.id.startsWith('member-')).length,
      ScriptApi.properties.values.expand((m) => m.keys).length,
    );
  });

  test('词条、单位、信号和状态引用提供对应名称，ID 与文字分隔', () {
    final doc = ScriptBlocks.parse(
      'on signal("电台") { add(me, "侦察", 1); emit("确认", 2); }',
    );
    final c = catalog(doc);
    expect(
      c.references(ScriptRefType.signal, 'emit'),
      containsAll(['确认', '电台']),
    );
    expect(c.references(ScriptRefType.state, 'add'), contains('侦察'));
    for (final id in c.references(ScriptRefType.unit, 'spawn')) {
      expect(e.rules[id].kind.isUnit, isTrue);
      expect(e.rules[id].kind, isNot(CardKind.headquarters));
    }
    final key = doc.at(doc.source.indexOf('侦察'))!;
    final slot = doc.location(key)!;
    expect(doc.reference(slot), ScriptRefType.state);
    expect(c.values(slot).every((v) => v.block.kind == BlockKind.text), isTrue);
  });

  test('运算可包裹、改符号与取出，组合函数保留原表达式', () {
    final doc = ScriptBlocks.parse('on deploy {damage(enemyHQ, 1 + 2 * 3);}');
    final value = doc.declarations.first.body.first.inputs.first.inputs.last;
    final options = catalog(doc).values(doc.location(value)!);
    ScriptBlocks use(String id) =>
        doc.replace(value, options.firstWhere((o) => o.id == id).block);
    expect(use('operator--').source, contains('1 - 2 * 3'));
    expect(use('op-*').source, contains('(1 + 2 * 3) * 1'));
    expect(use('call-max').source, contains('max(1 + 2 * 3, 1)'));
    expect(
      doc.replace(value, value.inputs.last).source,
      contains('damage(enemyHQ, 2 * 3)'),
    );
  });

  test('局部名和参数重排精确更新读取、赋值与调用，不改同名邻域和字符串', () {
    final doc = ScriptBlocks.parse('''fn 加法(甲: int, 乙: int) -> int {
      甲 += 乙;
      return 甲;
    }
    on deploy {
      // 甲保持
      var 甲 = 1;
      甲 += 1;
      trace("甲");
      damage(enemyHQ, 加法(甲, 4));
    }
    on death {var 甲 = 7; trace(甲);}''');
    final variable = doc.declarations[1].body[1];
    final renamed = doc.renameLocal(variable, '甲', '火力');
    expect(renamed.source, contains('火力 += 1'));
    expect(renamed.source, contains('加法(火力, 4)'));
    expect(renamed.source, contains('甲 += 乙;'));
    expect(renamed.source, contains('trace(甲);'));
    expect(renamed.source, contains('trace("甲");'));
    expect(renamed.source, contains('甲保持'));
    final fn = renamed.functions['加法']!;
    ScriptBlocks change(List<int?> indices) => renamed.signature(
      fn,
      name: '合击',
      result: ScriptType.number,
      parameters: [
        (name: '左', type: ScriptType.number),
        (name: '右', type: ScriptType.number),
        (name: '增援', type: ScriptType.flag),
      ],
      previous: indices,
      fill: catalog(renamed).defaultValue,
    );
    final edited = change([1, 0, null]);
    expect(edited.source, contains('合击(4, 火力, true)'));
    expect(edited.source, contains('右 += 左;'));
    expect(edited.source, contains('return 右;'));
    expect(edited.source, isNot(contains('加法')));
    expect(
      CardScript.compile(edited.source).problem,
      isNull,
      reason: edited.source,
    );
    expect(() => change([0, 0, null]), throwsA(isA<ScriptProblem>()));
    expect(() => change([0, 9, null]), throwsA(isA<ScriptProblem>()));
  });

  test('只显示当前分支已声明的变量、循环控制和可写对象', () {
    final doc = ScriptBlocks.parse('''on deploy {
      let 只读 = 1;
      if true { var 另一个 = 1; }
      else { for 目标 in enemies {var 总数 = 0; 总数 += 目标.attack;} }
      var 之后 = 2;
    }''');
    final head = doc.declarations.single;
    final loop = head.body[1].alternate.single;
    final gap = BlockSlot(loop, BlockPart.body, 1);
    final c = catalog(doc);
    final scope = doc.scope(gap);
    expect(scope.locals.keys, unorderedEquals(['只读', '目标', '总数']));
    expect(scope.writable, unorderedEquals(['目标', '总数']));
    expect(scope.typeOf('目标'), ScriptType.unit);
    expect(
      c.statements(gap).map((e) => e.id),
      containsAll(['continue', 'break', 'assign-总数']),
    );
    expect(
      c.statements(doc.location(loop)!).map((e) => e.id),
      isNot(contains('continue')),
    );
    expect(
      c.defaultValue(ScriptType.unit, fn: 'damage', scope: scope).value,
      '目标',
    );
  });
}
