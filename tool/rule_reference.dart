import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/linter.dart';

/// Keep the author-facing spelling in lockstep with the engine and workshop.
void main(List<String> args) {
  final labels =
      jsonDecode(File('content/zh_CN.json').readAsStringSync()) as Map;
  final doc = StringBuffer();
  void line([String value = '']) => doc.writeln(value);
  void table<T extends Enum>(
    String title,
    String prefix,
    List<T> values, {
    String? note,
    String? column,
    String Function(T)? detail,
  }) {
    line('## $title');
    line();
    if (note != null) {
      line(note);
      line();
    }
    line('| 取值 | 编辑器显示 |${column == null ? '' : ' $column |'}');
    line('| --- | --- |${column == null ? '' : ' --- |'}');
    for (final v in values) {
      final key = '$prefix.${v.name}';
      final name = labels[key];
      if (name == null) throw StateError('Missing $key');
      final info = detail?.call(v);
      line('| `${v.name}` | $name |${info == null ? '' : ' $info |'}');
    }
    line();
  }

  line(
    '''# 工坊规则文本速查

[从示例开始](ADVANCED_EDITOR.md) · [领航炮手的完整规则](examples/buoy.json) · [导入与导出](CONTENT.md)

按工坊「规则文本」的格式填写。枚举值区分大小写。先选模板、点「复制规则」再改其中一项，可以直接观察预览变化。

| 位置 | 常用字段 |
| --- | --- |
| 最外层 | 能力数组。清空能力用 `[]`，指令和反制仍需有有效效果才能保存 |
| 能力 | `trigger`、`effects` 必填。可用 `condition`、`skill`、`branch`、`limit`、`uses`、`lifetime`、`stackLimit`、`bearer` |
| 条件 | 单项用 `test`，按需补 `side`、`compare`、`value`、`key`、`trait`、`kind` 或公式 `measure`。多项用 `join` 和条件数组 `children` |
| 效果 | `type` 必填。`selector` 默认自身。数值默认 `amount = 1`，防御变化默认 `defense = 0`。选用的数值公式优先于常数 |
| 目标 | `target` 必填。可选 `side`、`kind`、`trait`、`includeHq`、`lane`、`maxAttack` 和复合筛选 `where`。部分效果可选 `allowEmpty`、`radius`、`shuffled`、`skip`、`take` 或 `takeFrom`、`union` |
| 公式 | `metric` 必填。可选 `side`、`where`、`key`、`factor`、`divisor`、`offset`、`cap`。公式放入 `amountFrom`、`defenseFrom`、`takeFrom`、`repeat` 或条件的 `measure` |
| 牌筛选 | `family`、`kind`、`nation`、`rarity`、`skill`、`id`、`external`、`trait`、`without`。场上可增加 `lane` 及按上下文选择 `other`、`sameName` |
| 数值筛选 | `minAttack`、`maxAttack`、`minHealth`、`maxHealth`、`minPrintedHealth`、`minCost`、`maxCost`、`minOperation`、`maxOperation`、`minTraits`、`maxTraits`。所有条件同时满足 |
| 调整 | `adjust` 可填 `attack`、`health`、`cost`、`operation`，副本还可选 `resistance`、`grant`、`second`。默认改变量，`absolute = true` 表示指定值 |

'''
        .trimRight(),
  );
  line();
  table(
    '触发时机 trigger',
    'trigger',
    Trigger.values,
    note: '指令的持续时机用于 `next`、`turn` 或 `ongoing`。本回合结束后，`turn` 会先于 `refill` 和 `turnStart` 失效，这两个时机须用 `next` 或 `ongoing`。授予亡计另用 `death` 和 `bearer`。旧版 `capture` 仅在夺取前线时响应，通常建议选 `enterFront`。',
    column: '可选来源',
    detail: (v) => [
      if (CardLinter.allowsTrigger(CardKind.infantry, v)) '单位与总部',
      if (CardLinter.allowsTrigger(CardKind.order, v)) '指令',
      if (CardLinter.allowsTrigger(CardKind.counter, v)) '反制',
      if (v.schedulable) '持续指令',
    ].join('、'),
  );
  table(
    '效果 type',
    'effect',
    EffectType.values,
    note: '右栏列出常用参数。`amountFrom` 指动态数值，`match` 用于筛选牌，`selector.where` 用于筛选单位。指定牌时用 `token` 填写卡牌 ID。选择目标会更新下一步可用的 `previous`。',
    column: '关联参数',
    detail: (v) {
      final fields = [
        if (v.boardEffect) 'selector',
        if (v.hasFormula) 'amountFrom',
        if (v == EffectType.buff) 'defenseFrom',
        if (v.usesKey || v == EffectType.discover) 'key',
        if (v.adjustable) 'adjust',
        if (v.matchesCards) 'match',
        if (v.deploys) 'destination',
        if (v.copyOrigin) 'origin',
        if (v.copyOrigin ||
            const {
              EffectType.summon,
              EffectType.convert,
              EffectType.redeploy,
            }.contains(v))
          'token',
        if (v == EffectType.discard || v == EffectType.modifyCards) 'zone',
        if (v == EffectType.redeploy) 'farewell',
        if (v == EffectType.convert) 'scope',
        if (v == EffectType.passive) 'passive',
        if (v == EffectType.grant || v == EffectType.remove) 'trait',
        if (v == EffectType.randomReward || v == EffectType.modifyCards)
          'traits',
      ];
      return fields.isEmpty ? '—' : fields.map((field) => '`$field`').join('、');
    },
  );
  table(
    '数值来源 metric',
    'metric',
    Metric.values,
    note: '默认 `factor = 1`、`divisor = 1`、`offset = 0`、`cap = 999`。先乘再除，向零取整，然后加偏移，最后按绝对值封顶。分母为 1 至 99，倍率为非零整数且绝对值最多 99。上一步目标数需要前面至少有一个效果。',
    column: '选择来源',
    detail: (v) {
      final tags = [
        if (v.usesSide) '`side`',
        if (v.filterable) '`where`',
        if (v.usesKey) '`key`',
        if (v.self) '需要自身',
        if (v.target) '需要目标',
      ];
      return tags.isEmpty ? '—' : tags.join('、');
    },
  );
  table('目标 target', 'target', Target.values);
  table('条件 test', 'predicate', Predicate.values);
  table('条件组合 join', 'join', Junction.values);
  table('数量比较 compare', 'compare', Compare.values);
  table('分支 branch', 'branch', Branch.values);
  table('持续时间 lifetime', 'lifetime', Lifetime.values);
  table('每回合限次 limit', 'limit', RepeatLimit.values);
  table(
    '常驻规则 passive',
    'passive',
    Passive.values,
    note: '使用 `trigger = passive` 和 `type = passive`。同一种常驻规则不可在同一张牌上重复出现。根据类型和牌型，仍需通过卡牌体检。',
    column: '关联参数',
    detail: (v) => [
      if (v.hasAmount) '`amount`',
      if (v.filtered) '`match`',
      if (!v.hasAmount && !v.filtered) '—',
    ].join('、'),
  );
  table('阵列 lane', 'lane', Lane.values);
  table(
    '所属方 side',
    'side',
    Allegiance.values,
    note: '`any` 用于前线归属时表示无人控制。计数、指挥点等单方指标只能选择己方或敌方。',
  );
  table('筛选类别 family', 'family', Family.values);
  table('牌型 kind', 'kind', CardKind.values);
  table('稀有度 rarity', 'rarity', Rarity.values);
  table(
    '词条 trait',
    'trait',
    Trait.values,
    note: '可供筛选的词条中有些只能在战斗中获得。例如 `captured` 和 `veteran` 不能直接写入初始词条。',
  );
  table('副本来源 origin', 'origin', CopySource.values);
  table('部署区域 destination', 'destination', Destination.values);
  table('作用区域 zone', 'zone', Zone.values);
  table('重新部署前的亡计 farewell', 'farewell', Farewell.values);
  table('转换范围 scope', 'convert', ConvertScope.values);
  line(
    '此表由 [tool/rule_reference.dart](../tool/rule_reference.dart) 从引擎枚举和中文界面文案生成。',
  );
  final file = File('docs/RULE_REFERENCE.md');
  if (args.contains('--check')) {
    if (file.readAsStringSync() != doc.toString()) {
      throw StateError(
        'Run dart tool/rule_reference.dart to refresh the field reference.',
      );
    }
  } else {
    file.writeAsStringSync(doc.toString());
  }
}
