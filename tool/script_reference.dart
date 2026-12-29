import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/script_help.dart';

/// Compile the guide snippets and generate the tables from the same API and
/// compatibility predicates that drive completion, validation and dispatch.
void main(List<String> args) {
  final file = File('docs/SCRIPT_API.md');
  final translations =
      jsonDecode(File('content/zh_CN.json').readAsStringSync()) as Map;
  final empty = RuleBook(
    cards: const [],
    factions: const [],
    keywords: [ScriptKeyword.resistance],
  );
  Iterable<ScriptHint> hints(CardKind? kind) => ScriptHelp.entries(
    empty,
    kind: kind,
    name: (id) => id,
    translate: (key) => translations[key] as String,
  );
  final all = hints(null).toList();
  final doc = StringBuffer();
  void line([String value = '']) => doc.writeln(value);
  String escape(String text) => text.replaceAll('|', r'\|');
  void table(List<String> headers, Iterable<List<String>> rows) {
    void write(List<String> row) => line('| ${row.map(escape).join(' | ')} |');
    write(headers);
    write([for (final _ in headers) '---']);
    for (final row in rows) {
      write(row);
    }
    line();
  }

  line('# LSCards 卡牌脚本接口');
  line();
  line(
    '[编程入门与完整示例](SCRIPTING.md) · [工坊指南](CONTENT.md) · [规则文本字段](RULE_REFERENCE.md)',
  );
  line();
  line(
    '本页由 `dart tool/script_reference.dart` 从高级编辑器使用的接口表生成。'
    '在编辑器打开「编程参考」可以搜索中文说明并插入对应语句。',
  );
  line();
  line('## 事件');
  line();
  line(
    '同一个词条中的所有事件都必须适用于绑定的牌型。'
    '标注「仅词条」的事件只能写在词条库，查询事件的每条执行路径都要返回整数。',
  );
  line();
  table(
    ['声明', '牌型', '说明'],
    [
      for (final h in all.where((h) => h.section == ScriptSection.events))
        [
          h.symbol == 'signal' ? '`on signal("信号名")`' : '`${h.label}`',
          [
            if (CardScript.allows(CardKind.infantry, h.symbol)) '单位',
            if (CardScript.allows(CardKind.order, h.symbol)) '指令',
            if (CardScript.allows(CardKind.counter, h.symbol)) '反制',
            if (CardScript.allows(CardKind.headquarters, h.symbol)) '总部',
          ].join('、'),
          [
            if (ScriptApi.keywordEvents.contains(h.symbol)) '仅词条',
            if (ScriptApi.queries.contains(h.symbol)) '只读查询',
            h.detail,
          ].join(' · '),
        ],
    ],
  );

  line('## 函数');
  line();
  line(
    '类型后的问号标出可选参数。`owner` 可传玩家或单位，`any` 可传任意有值的表达式，'
    '`void` 表示没有返回值。编号、计数名和信号名使用带引号的常量。'
    '条件、目标筛选和查询只能调用只读函数。',
  );
  line();
  table(
    ['调用与返回值', '只读', '说明'],
    [
      for (final e in ScriptApi.functions.entries)
        [
          '`${e.value.signature(e.key)}`',
          e.value.pure ? '是' : '否',
          e.value.help,
        ],
    ],
  );

  for (final (section, title) in [
    (ScriptSection.data, '变量与属性'),
    (ScriptSection.syntax, '语法和手选目标'),
    (ScriptSection.keywords, '系统词条与兼容词条编号'),
  ]) {
    line('## $title');
    line();
    if (section == ScriptSection.keywords) {
      line(
        '用 `has(u, "guard")` 检查守护。自创词条用当前模组中定义的固定编号。'
        '`resistance` 的默认行为来自可编辑的兼容定义。',
      );
      line();
    }
    table(
      ['写法', '说明'],
      [
        for (final h in hints(
          CardKind.infantry,
        ).where((h) => h.section == section))
          ['`${h.label}`', h.detail],
      ],
    );
  }
  final output = '${doc.toString().trimRight()}\n';
  if (args.contains('--check')) {
    if (!file.existsSync() || file.readAsStringSync() != output) {
      throw StateError(
        'Run dart tool/script_reference.dart to refresh ${file.path}',
      );
    }
    final guide = File('docs/SCRIPTING.md').readAsStringSync();
    final samples = RegExp(r'```lscards\n([\s\S]*?)\n```').allMatches(guide);
    if (samples.isEmpty) throw StateError('No script examples in guide');
    for (final sample in samples) {
      final program = CardScript.compile(sample[1]!);
      if (program.problem case final issue?) {
        throw StateError('$issue\n${sample[1]}');
      }
    }
    stdout.writeln('Compiled ${samples.length} guide examples.');
  } else {
    file.writeAsStringSync(output);
  }
  stdout.writeln(
    '${ScriptApi.names.length} events, ${ScriptApi.functions.length} functions.',
  );
}
