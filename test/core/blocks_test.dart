import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  ScriptBlocks roundTrip(String original) {
    final code = CardScript.compile(original);
    expect(code.problem, isNull, reason: original);
    final doc = ScriptBlocks.parse(original);
    expect(doc.source, original);
    final rendered = ScriptBlocks.build(doc.root);
    final reparsed = ScriptBlocks.parse(rendered.source);
    final script = CardScript.compile(rendered.source);
    expect(script.problem, isNull, reason: rendered.source);
    expect(ScriptBlocks.build(reparsed.root).source, rendered.source);
    expect(script.calls, code.calls);
    expect(
      script.references.map((e) => (e.type, e.id)),
      code.references.map((e) => (e.type, e.id)),
    );
    expect(
      script.handlers.map((e) => (e.event, e.signal, e.conditional)),
      code.handlers.map((e) => (e.event, e.signal, e.conditional)),
    );
    for (final block in rendered.root.walk) {
      final span = rendered.span(block);
      if (block == rendered.root) continue;
      expect(span.start, lessThan(span.end));
      expect(rendered.at(span.start), isNotNull);
    }
    return rendered;
  }

  test('源码与积木双向转换覆盖教程、示例与内置词条，不编辑则逐字保留', () {
    for (final path in ['docs/SCRIPTING.md', 'docs/BLOCKS.md', 'README.md']) {
      for (final match in RegExp(
        r'```lscards\n([\s\S]*?)\n```',
      ).allMatches(File(path).readAsStringSync())) {
        roundTrip(match[1]!);
      }
    }
    roundTrip(ScriptKeyword.resistance.source);
    roundTrip(File('docs/examples/relay.ls').readAsStringSync());
    roundTrip('');
  });

  test('文字、注释、目标过滤、空分支、信号和有类型的函数保留结构', () {
    final d = roundTrip(r'''# 顶层
fn 谁(人:player, 列表:units, 值:int, 提示:text, 定义:bool, 备选:unit): unit {
  // 内层
  if (定义 && 提示 != "# // \"") {
    return 列表[值]; // 同行
  } else if (人.front) {return 人.hq;}
  return 备选;
}
target enemyAll where !target.immune;
on deploy when me.handSize < 5 {
  if true {} else {}
  let 目标 = 谁(me, enemies, 0, "提示", false, enemyHQ);
  emit("电台", 目标.defense);
}
on signal("电台") {
  trace(value);
}''');
    expect(d.root.walk.where((b) => b.kind == BlockKind.comment).length, 3);
    expect(d.declarations.first.kind, BlockKind.comment);
    expect(d.source, contains('else {'));
    expect(d.at(d.source.indexOf('enemyHQ'))?.value, 'enemyHQ');
    expect(d.at(d.source.indexOf('defense'))?.value, 'defense');
    expect(d.functions['谁']!.parameters.length, 6);
  });

  test('最少括号不会更改求值顺序，编辑后可直接在实战引擎运行', () {
    final doc = roundTrip('''on deploy {
      var 次数 = 1;
      次数 += 2; 次数 -= 1; 次数 *= 2;
      次数 /= 2; 次数 %= 3;
      for (对手 in enemies) {
        if 对手.alive { continue; } else { break; }
      }
      repeat 次数 {
        if !(false || 2 < 1) && true {
          damage(enemyHQ, 9 - (4 - 2) - (1 + 1) * 2);
        }
      }
      return;
    }''');
    final spellCard = spell(
      'action',
      const [],
    ).copyWith(script: doc.source, abilities: const []);
    final before = arena(hand: ['action']);
    final after = act(before, const Play(0), game: engine([spellCard])).state;
    expect(after.piece(2)!.health, before.piece(2)!.health - 6);
  });

  test('每种二元运算放在左右两侧，积木重排括号后都保留求值顺序', () {
    // Compare syntax even for unfinished expressions with mixed types. The
    // user must be able to replace just one operand at a time in the editor.
    const operators = [
      '||',
      '&&',
      '==',
      '!=',
      '<',
      '<=',
      '>',
      '>=',
      '+',
      '-',
      '*',
      '/',
      '%',
    ];
    Iterable<(BlockKind, String, int)> tree(ScriptBlocks document) =>
        document.root.walk.map((b) => (b.kind, b.value, b.inputs.length));
    for (final a in operators) {
      for (final b in operators) {
        final doc = ScriptBlocks.parse(
          'on deploy {trace((1 $a 2) $b 3); trace(1 $a (2 $b 3));}',
        );
        final code = ScriptBlocks.build(doc.root).source;
        expect(tree(ScriptBlocks.parse(code)), tree(doc), reason: code);
      }
    }
  });

  test('所有事件、内建函数与可选参数都可还原', () {
    for (final name in ScriptApi.names) {
      final tag = name == 'signal' ? 'signal("返航")' : name;
      roundTrip(
        'on $tag {${ScriptApi.queries.contains(name) ? 'return 0;' : ''}}',
      );
    }
    for (final e in ScriptApi.functions.entries) {
      final fn = e.value;
      for (
        var n = fn.parameters.length - fn.optional;
        n <= fn.parameters.length;
        n++
      ) {
        final arguments = fn.parameters
            .take(n)
            .map(
              (t) => switch (t) {
                ScriptType.number || ScriptType.any => '1',
                ScriptType.flag => 'true',
                ScriptType.text => '"test"',
                ScriptType.unit => 'self',
                ScriptType.side || ScriptType.holder => 'me',
                ScriptType.group => 'allies',
                ScriptType.nothing => throw StateError('void'),
              },
            )
            .join(', ');
        final name = switch (e.key) {
          'cancel' => 'enemyPlay',
          'redirect' => 'beforeHqHurt',
          _ => 'deploy',
        };
        roundTrip('on $name { ${e.key}($arguments); }');
      }
    }
  });

  test('跨分支、同列表移动，复制和参数互换不会丢失积木', () {
    var doc = ScriptBlocks.parse(
      'on deploy {if true {draw(me, 2); damage(hq, 3);} else {trace(4);}}',
    );
    ScriptBlock branch() => doc.declarations.single.body.single;
    final draw = branch().body.first;
    final hit = branch().body.last;
    final trace = branch().alternate.first;
    doc = doc.move(draw, doc.location(hit)!.after);
    expect(branch().body, [hit, draw]);
    doc = doc.move(draw, doc.location(trace)!);
    expect(branch().body, [hit]);
    expect(branch().alternate, [draw, trace]);
    final copy = trace.duplicate();
    doc = doc.change(insert: copy, slot: doc.location(draw)!.after);
    expect(branch().alternate, [draw, copy, trace]);
    doc = doc.change(remove: trace);
    expect(branch().alternate, [draw, copy]);
    doc = doc.swap(
      draw.inputs.single.inputs.last,
      hit.inputs.single.inputs.last,
    );
    expect(doc.source, contains('damage(hq, 2)'));
    expect(doc.source, contains('draw(me, 3)'));
    expect(
      () => doc.move(branch(), doc.location(copy)!),
      throwsA(isA<ScriptProblem>()),
    );
    expect(
      () => doc.change(insert: copy, slot: doc.location(copy)!),
      throwsA(isA<ScriptProblem>()),
    );
    expect(
      () => doc.replace(copy, doc.declarations.single),
      throwsA(isA<ScriptProblem>()),
    );
    roundTrip(doc.source);
  });

  test('允许临时缺少事件及类型错误，损坏的语法、越界或非法名称无法覆盖原稿', () {
    const src = 'fn 测试() {trace(缺少); }';
    final d = ScriptBlocks.parse(src);
    expect(CardScript.compile(d.source).valid, isFalse);
    expect(
      () => ScriptBlocks.parse('on deploy {'),
      throwsA(isA<ScriptProblem>()),
    );
    expect(
      () => ScriptBlocks.parse('on deploy {}${' ' * CardScript.maxBytes}'),
      throwsA(isA<ScriptProblem>()),
    );
    expect(
      () => d.replace(
        d.declarations.first,
        d.declarations.first.copyWith(value: 'a() {} fn b'),
      ),
      throwsA(isA<ScriptProblem>()),
    );
    expect(d.source, src);
  });
}
