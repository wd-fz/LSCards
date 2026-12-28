import 'dart:convert';

import '../core/core.dart';

/// The compiler owns the list and types of available symbols. These are only
/// captions and insertion behavior for the editor and generated reference.
enum ScriptSection {
  events('事件'),
  calls('函数'),
  data('变量'),
  syntax('语法'),
  keywords('词条'),
  cards('卡牌');

  const ScriptSection(this.nameZh);
  final String nameZh;
}

final class ScriptHint {
  const ScriptHint(
    this.section,
    this.symbol,
    this.label,
    this.detail,
    this.insert, {
    this.cardKind,
  });
  final CardKind? cardKind;
  final ScriptSection section;
  final String symbol, label, detail;

  /// The editor puts the cursor at the first vertical marker, then removes it.
  final String insert;
  bool matches(String q) =>
      q.isEmpty || '$symbol $label $detail'.toLowerCase().contains(q);
}

abstract final class ScriptHelp {
  static const names = <String, String>{
    'me': '本方玩家',
    'foe': '对方玩家',
    'active': '当前行动的玩家',
    'self': '脚本所属单位或总部。指令、反制没有自身单位',
    'target': '本次打出时选择的目标，或事件提供的目标',
    'source': '事件来源。无来源为 none',
    'hq': '本方总部',
    'enemyHQ': '敌方总部',
    'none': '没有单位',
    'allies': '本方场上单位，不含总部',
    'others': '除自身之外的本方单位',
    'enemies': '可见敌方单位，不含总部',
    'board': '双方可见单位，不含总部',
    'value': '事件携带的整数、信号数值或查询初始值',
    'level': '当前词条的层数。卡牌脚本中为 1',
    'turn': '当前回合数',
    'cardId': '本牌的编号',
    'playedId': '本次事件涉及的牌编号',
    'playedKind': '涉及牌的类型，如 "tank" 或 "order"',
    'event': '当前事件名',
  };

  static const properties = <String, String>{
    'attack': '攻击力',
    'defense': '当前防御',
    'health': '当前防御',
    'maxDefense': '防御上限',
    'cost': '卡牌费用',
    'operation': '行动费用',
    'armor': '重甲层数',
    'uid': '对局中的单位编号',
    'slot': '所在线中从 0 开始的位置',
    'owner': '当前控制者',
    'kind': '卡牌类型',
    'id': '卡牌编号',
    'nation': '阵营编号',
    'front': '是否在前线，或玩家是否控制前线',
    'wounded': '是否受伤',
    'alive': '是否还在场上',
    'fresh': '是否刚部署',
    'suppressed': '是否被抑制',
    'pinned': '是否被压制',
    'hq': '是否是总部，或玩家的总部',
    'air': '是否为空中单位',
    'ground': '是否为地面单位',
    'immune': '是否免疫',
    'credits': '当前指挥点',
    'slots': '当前点槽',
    'handSize': '手牌数量',
    'deckSize': '牌库剩余张数',
    'losses': '己方累计损失的单位数',
    'lostSlots': '累计损失的点槽数',
    'units': '玩家的场上单位',
    'other': '另一位玩家',
    'length': '列表长度',
    'empty': '列表是否为空',
  };

  static const _syntax = <(String, String, String)>[
    ('on … when …', '仅在条件为真时执行事件。条件不能改变局面或取随机数。', 'on ¦ when true {\n  \n}'),
    (
      'fn 名称(参数: 类型): 类型',
      '自定义函数。类型有 int、bool、text、unit、units、player 和 void。',
      'fn ¦(n: int): int {\n  return n;\n}',
    ),
    ('let 名称 = 表达式', '定义只读局部变量，可用中文命名。', 'let ¦ = '),
    ('var 名称 = 表达式', '定义可变局部变量，支持 =、+=、-=、*=、/= 和 %=。', 'var ¦ = '),
    ('if … else …', '按条件分支。逻辑运算使用 &&、|| 和 !。', 'if ¦ {\n  \n} else {\n  \n}'),
    ('for 单位 in 列表', '遍历一次列表快照，单位状态跟随实际结算。', 'for u in ¦ {\n  \n}'),
    ('repeat 次数', '重复执行，单次上限 64 次。', 'repeat ¦ {\n  \n}'),
    ('break', '退出当前循环。', 'break;'),
    ('continue', '跳到下一轮循环。', 'continue;'),
    ('return', '提前结束本段代码，或返回函数和查询的结果。', 'return ¦;'),
    ('[下标]', '列表从 0 开始。超出范围返回 none。', '[¦]'),
    ('// 注释', '注释不会参与执行。', '// ¦'),
  ];

  static Iterable<ScriptHint> entries(
    RuleBook book, {
    required CardKind? kind,
    required String Function(String) name,
    required String Function(String) translate,
  }) sync* {
    for (final event in ScriptApi.names) {
      if (kind != null &&
          (!CardScript.allows(kind, event) ||
              ScriptApi.keywordEvents.contains(event))) {
        continue;
      }
      final title =
          ScriptApi.specialEvents[event] ?? translate('trigger.$event');
      final label = switch (event) {
        'enemyAttack' => '$title。source 是攻击者，target 是被攻击单位或总部',
        'enemyPlay' => '$title。target 是指定目标，无目标为 none。激活反制时不会触发脚本',
        'kill' => '$title。target 可读取被击毁单位离场时的属性，无法再对它施加效果',
        _ => title,
      };
      final signal = event == 'signal';
      final query = ScriptApi.queries.contains(event);
      final body = query
          ? 'return ¦${event == 'entry' ? '0' : 'value'};'
          : signal
          ? ''
          : '¦';
      yield ScriptHint(
        ScriptSection.events,
        event,
        'on $event',
        label,
        'on $event${signal ? '("¦")' : ''} {\n  $body\n}',
      );
    }
    for (final e in ScriptApi.functions.entries) {
      if (e.key == 'cancel' || e.key == 'redirect') {
        if (kind != null && kind != CardKind.counter) continue;
      }
      yield ScriptHint(
        ScriptSection.calls,
        e.key,
        e.value.signature(e.key),
        e.value.help,
        '${e.key}(${e.value.parameters.isEmpty ? '' : '¦'})',
      );
    }
    for (final e in ScriptApi.variables.entries) {
      yield ScriptHint(
        ScriptSection.data,
        e.key,
        '${e.key}  ·  ${e.value.label}',
        names[e.key]!,
        e.key,
      );
    }
    for (final t in ScriptApi.properties.entries) {
      for (final p in t.value.entries) {
        yield ScriptHint(
          ScriptSection.data,
          '.${p.key}',
          '${t.key.label}.${p.key}  ·  ${p.value.label}',
          properties[p.key]!,
          '.${p.key}',
        );
      }
    }
    if (kind == CardKind.order || (kind?.isUnit ?? false)) {
      for (final e in ScriptApi.targets.entries) {
        final side = switch (e.value.side) {
          Allegiance.ally => '友方',
          Allegiance.enemy => '敌方',
          _ => '任意',
        };
        yield ScriptHint(
          ScriptSection.syntax,
          'target ${e.key}',
          'target ${e.key}',
          '手选$side单位${e.value.includeHq ? "或总部" : ""}。可追加 where 条件。',
          'target ${e.key}¦;',
        );
      }
    }
    for (final (label, detail, insert) in _syntax) {
      yield ScriptHint(
        ScriptSection.syntax,
        label.split(' ').first,
        label,
        detail,
        insert,
      );
    }
    for (final k in book.keywords.values) {
      yield ScriptHint(
        ScriptSection.keywords,
        k.id,
        '${k.name} · ${k.id}',
        k.description.isEmpty ? '自定义词条，上限 ${k.maxStacks} 层。' : k.description,
        jsonEncode(k.id),
      );
    }
    for (final t in Trait.values) {
      if (book.keywords.containsKey(t.name) || t == Trait.resistance) continue;
      yield ScriptHint(
        ScriptSection.keywords,
        t.name,
        '${translate('trait.${t.name}')} · ${t.name}',
        '系统战斗词条',
        jsonEncode(t.name),
      );
    }
    for (final c in book.cards.values) {
      if (c.kind == CardKind.headquarters) continue;
      yield ScriptHint(
        ScriptSection.cards,
        c.id,
        name(c.id),
        '${c.id} · ${c.kind.name}',
        jsonEncode(c.id),
        cardKind: c.kind,
      );
    }
  }

  static final _fragment = RegExp(r'[a-zA-Z0-9_\u3400-\u9fff]+$');
  static final _member = RegExp(r'([a-zA-Z0-9_\u3400-\u9fff]+)\.$');
  static final _event = RegExp(r'\bon\s+$');

  /// Completion only replaces the unfinished symbol at the caret. Members
  /// are narrowed by receiver type when it is a known global.
  static ({int start, List<ScriptHint> hints}) complete(
    String text,
    int caret,
    List<ScriptHint> index,
  ) {
    final offset = caret.clamp(0, text.length);
    final prior = text.substring(0, offset);
    final scope = ScriptSymbols.before(prior);
    if (scope.quote case final start?) {
      final q = prior.substring(start).toLowerCase();
      final ref = scope.expected;
      final ids = <ScriptHint>[
        if (ref == ScriptRefType.state || ref == ScriptRefType.signal)
          for (final id in scope.literals[ref] ?? const <String>{})
            ScriptHint(
              ScriptSection.data,
              id,
              id,
              ref == ScriptRefType.state ? '已有计数' : '已有信号',
              jsonEncode(id),
            ),
        for (final h in index)
          if (switch (ref) {
            ScriptRefType.card => h.section == ScriptSection.cards,
            ScriptRefType.unit => h.cardKind?.isUnit ?? false,
            ScriptRefType.keyword => h.section == ScriptSection.keywords,
            _ => false,
          })
            h,
      ];
      return (
        start: start,
        hints: ids
            .where(
              (h) =>
                  h.symbol.toLowerCase().startsWith(q) ||
                  h.label.toLowerCase().contains(q),
            )
            .toList(),
      );
    }
    final word = _fragment.firstMatch(prior)?.group(0) ?? '';
    final left = prior.substring(0, prior.length - word.length);
    final dot = left.endsWith('.');
    final owner = _member.firstMatch(left)?.group(1);
    final receiver = ScriptApi.variables[owner] ?? scope.locals[owner];
    final event = _event.hasMatch(left);
    final query = word.toLowerCase();
    final symbols = <String>{};
    final hints = <ScriptHint>[];
    if (!event && !dot) {
      for (final name in scope.locals.keys) {
        if (name.toLowerCase().startsWith(query) && symbols.add(name)) {
          hints.add(ScriptHint(ScriptSection.data, name, name, '局部变量', name));
        }
      }
      for (final e in scope.functions.entries) {
        final name = e.key;
        if (name.toLowerCase().startsWith(query) && symbols.add(name)) {
          hints.add(
            ScriptHint(
              ScriptSection.calls,
              name,
              e.value.label,
              '自定义函数',
              '$name(${e.value.hasArgs ? '¦' : ''})',
            ),
          );
        }
      }
    }
    for (final h in index) {
      if (event && h.section != ScriptSection.events) continue;
      if (dot) {
        if (!h.symbol.startsWith('.') ||
            receiver != null && !h.label.startsWith('${receiver.label}.')) {
          continue;
        }
      } else if (h.symbol.startsWith('.')) {
        continue;
      }
      if (h.section == ScriptSection.cards ||
          h.section == ScriptSection.keywords) {
        continue;
      }
      final symbol = dot ? h.symbol.substring(1) : h.symbol;
      if (symbol.toLowerCase().startsWith(query) && symbols.add(symbol)) {
        hints.add(h);
      }
    }
    return (start: offset - word.length - (dot ? 1 : 0), hints: hints);
  }
}
