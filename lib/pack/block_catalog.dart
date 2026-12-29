import '../core/core.dart';
import 'script_help.dart';

enum BlockGroup {
  event('事件'),
  flow('控制'),
  combat('战斗'),
  supply('资源'),
  keyword('词条'),
  data('数据'),
  logic('运算'),
  function('函数'),
  note('注释');

  const BlockGroup(this.title);
  final String title;
}

extension BlockTypeName on ScriptType {
  String get caption => switch (this) {
    ScriptType.number => '整数',
    ScriptType.flag => '条件',
    ScriptType.text => '文字',
    ScriptType.side => '玩家',
    ScriptType.unit => '单位',
    ScriptType.group => '单位列表',
    ScriptType.nothing => '无返回值',
    ScriptType.holder => '单位或玩家',
    ScriptType.any => '任意值',
  };
}

final class BlockChoice {
  const BlockChoice(this.id, this.title, this.group, this.block, this.help);
  final String id, title, help;
  final BlockGroup group;
  final ScriptBlock block;
  bool matches(String query) =>
      '$title $id $help'.toLowerCase().contains(query.trim().toLowerCase());
}

/// Only labels, input suggestions and first values live here. Signatures,
/// target scopes and event availability come from the card language.
final class BlockCatalog {
  BlockCatalog({
    required this.doc,
    required this.book,
    required this.kind,
    required this.translate,
    required this.cardName,
  });
  final ScriptBlocks doc;
  final CardKind? kind;
  final RuleBook book;
  final String Function(String) translate, cardName;

  static const types = [
    ScriptType.number,
    ScriptType.flag,
    ScriptType.text,
    ScriptType.unit,
    ScriptType.group,
    ScriptType.side,
  ];
  static const targets = {
    'enemy': '敌方单位',
    'ally': '友方单位',
    'unit': '任意单位',
    'enemyAll': '敌方单位或总部',
    'allyAll': '友方单位或总部',
    'any': '任意单位或总部',
  };
  static const operators = {
    '+': '+',
    '-': '−',
    '*': '×',
    '/': '÷',
    '%': '取余',
    '==': '等于',
    '!=': '不等于',
    '>': '>',
    '>=': '≥',
    '<': '<',
    '<=': '≤',
    '&&': '并且',
    '||': '或者',
  };
  static const assignments = {
    '=': '设为',
    '+=': '增加',
    '-=': '减去',
    '*=': '乘以',
    '/=': '除以',
    '%=': '取余',
  };
  static const variables = {
    'me': '本方',
    'foe': '对方',
    'active': '行动方',
    'self': '自身',
    'target': '目标',
    'source': '来源',
    'hq': '本方总部',
    'enemyHQ': '敌方总部',
    'none': '无单位',
    'allies': '友军',
    'others': '其他友军',
    'enemies': '敌军',
    'board': '全场单位',
    'value': '事件数值',
    'level': '词条层数',
    'turn': '回合数',
    'cardId': '本牌编号',
    'playedId': '涉及牌编号',
    'playedKind': '涉及牌类型',
    'event': '事件名',
  };
  static const calls = {
    'min': '较小值',
    'max': '较大值',
    'abs': '绝对值',
    'clamp': '限制范围',
    'at': '按序取单位',
    'adjacent': '相邻',
    'neighbors': '邻军',
    'has': '拥有词条',
    'stacks': '读取层数',
    'count': '统计词条',
    'get': '读取计数',
    'roll': '随机整数',
    'pick': '随机单位',
    'shuffle': '打乱列表',
    'set': '写入计数',
    'add': '增减计数',
    'damage': '造成伤害',
    'blast': '群体伤害',
    'destroy': '摧毁',
    'heal': '增加防御',
    'buff': '调整攻防',
    'setAttack': '设置攻击',
    'setDefense': '设置防御',
    'setOperation': '设置行动费',
    'control': '接管',
    'convert': '转换',
    'link': '钳击',
    'suppress': '抑制',
    'pin': '压制',
    'recall': '回手',
    'retreat': '撤退',
    'ready': '就绪',
    'immune': '免疫',
    'grant': '赋予词条',
    'remove': '移除词条',
    'activate': '触发词条',
    'summon': '召唤',
    'create': '加入手牌',
    'shuffleIn': '洗入牌库',
    'draw': '抽牌',
    'discard': '弃牌',
    'credits': '增减指挥点',
    'slots': '增减点槽',
    'filledSlots': '增加填满的点槽',
    'intel': '情报',
    'cancel': '取消行动',
    'redirect': '转移伤害',
    'emit': '发送信号',
    'trace': '试算输出',
  };
  static const arguments = {
    'damage': ['对象', '点数'],
    'blast': ['列表', '点数'],
    'heal': ['对象', '点数'],
    'buff': ['对象', '攻击', '防御'],
    'clamp': ['数值', '下限', '上限'],
    'grant': ['单位', '词条', '层数'],
    'remove': ['单位', '词条', '层数'],
    'get': ['对象', '计数'],
    'add': ['对象', '计数', '变化'],
    'set': ['对象', '计数', '数值'],
    'count': ['列表', '词条'],
    'at': ['列表', '下标'],
    'roll': ['上限'],
    'emit': ['信号', '数值'],
    'link': ['单位', '攻击'],
    'convert': ['单位', '变为'],
    'draw': ['玩家', '张数'],
    'credits': ['玩家', '点数'],
    'slots': ['玩家', '点槽'],
    'filledSlots': ['玩家', '点槽'],
    'summon': ['玩家', '单位牌'],
    'create': ['玩家', '卡牌'],
    'shuffleIn': ['玩家', '卡牌'],
  };

  static BlockGroup groupOf(String call) => switch (call) {
    'damage' ||
    'blast' ||
    'destroy' ||
    'heal' ||
    'buff' ||
    'setAttack' ||
    'setDefense' ||
    'setOperation' ||
    'control' ||
    'convert' ||
    'link' ||
    'suppress' ||
    'pin' ||
    'recall' ||
    'retreat' ||
    'ready' ||
    'immune' ||
    'cancel' ||
    'redirect' ||
    'summon' => BlockGroup.combat,
    'draw' ||
    'discard' ||
    'credits' ||
    'slots' ||
    'filledSlots' ||
    'intel' ||
    'create' ||
    'shuffleIn' => BlockGroup.supply,
    'grant' ||
    'remove' ||
    'activate' ||
    'has' ||
    'stacks' ||
    'count' ||
    'emit' => BlockGroup.keyword,
    'set' ||
    'add' ||
    'get' ||
    'trace' ||
    'at' ||
    'neighbors' ||
    'shuffle' ||
    'pick' => BlockGroup.data,
    _ =>
      ScriptApi.functions.containsKey(call)
          ? BlockGroup.logic
          : BlockGroup.function,
  };

  String eventTitle(String symbol) => switch (symbol) {
    'price' => '计算费用',
    'incoming' => '承受伤害前',
    'entry' => '入场前',
    'signal' => '收到信号',
    'activate' => '主动触发',
    'stacksChanged' => '层数变化',
    'deploy' when kind == CardKind.order => '打出指令',
    _ => translate('trigger.$symbol'),
  };

  String property(String symbol, ScriptType owner) => switch (symbol) {
    'hq' => owner == ScriptType.side ? '总部' : '是总部',
    'front' => owner == ScriptType.side ? '控制前线' : '在前线',
    _ => ScriptHelp.properties[symbol] ?? symbol,
  };

  String referenceTitle(ScriptRefType type, String value) {
    if (type == ScriptRefType.keyword) {
      if (book.keywords[value] case final def?) return def.name;
      if (Trait.values.any((t) => t.name == value)) {
        return translate('trait.$value');
      }
    }
    if ((type == ScriptRefType.unit || type == ScriptRefType.card) &&
        book.cards.containsKey(value)) {
      return cardName(value);
    }
    return value;
  }

  Iterable<String> references(ScriptRefType type, String function) sync* {
    switch (type) {
      case ScriptRefType.keyword:
        yield* book.keywords.keys;
        for (final t in Trait.values) {
          if (book.keywords.containsKey(t.name) || t == Trait.resistance) {
            continue;
          }
          if (function == 'activate') continue;
          if ((function == 'grant' || function == 'remove') &&
              const {'captured', 'veteran', 'cooperation'}.contains(t.name)) {
            continue;
          }
          yield t.name;
        }
      case ScriptRefType.unit || ScriptRefType.card:
        for (final c in book.cards.values) {
          if (c.kind != CardKind.headquarters &&
              (type == ScriptRefType.card || c.kind.isUnit)) {
            yield c.id;
          }
        }
      case ScriptRefType.state || ScriptRefType.signal:
        yield* _names[type]!;
    }
  }

  // The program and book are immutable for this catalog. Opening the action
  // library asks for the same names many times. Walk each script just once.
  late final _names = _collectNames();
  Map<ScriptRefType, Set<String>> _collectNames() {
    final names = {
      ScriptRefType.state: <String>{},
      ScriptRefType.signal: <String>{},
    };
    for (final b in doc.root.walk) {
      if (b.kind == BlockKind.event && b.value == 'signal') {
        names[ScriptRefType.signal]!.add(b.name);
      }
      if (b.kind == BlockKind.text) {
        names[doc.reference(doc.location(b)!)]?.add(b.value);
      }
    }
    void include(CardScript script) {
      for (final ref in script.references) {
        names[ref.type]?.add(ref.id);
      }
    }

    for (final def in book.keywords.values) {
      include(def.program);
    }
    for (final card in book.cards.values) {
      if (card.script.isNotEmpty) include(card.program);
    }
    return names;
  }

  ScriptBlock defaultValue(
    ScriptType type, {
    String fn = '',
    int index = 0,
    BlockScope? scope,
  }) {
    final api = ScriptApi.functions[fn];
    if (index == api?.refIndex && api?.ref != null) {
      final ref = api!.ref!;
      return ScriptBlock(
        BlockKind.text,
        references(ref, fn).firstOrNull ??
            switch (ref) {
              ScriptRefType.signal => '信号',
              ScriptRefType.state => '计数',
              ScriptRefType.keyword => '词条',
              _ => '卡牌',
            },
      );
    }
    if (type == ScriptType.unit) {
      final loop = scope?.locals.entries
          .where((e) => e.value.declaration.kind == BlockKind.each)
          .lastOrNull;
      final hasTarget = doc.declarations.any((b) => b.kind == BlockKind.target);
      final enemy = const {
        'damage',
        'destroy',
        'control',
        'pin',
        'suppress',
        'recall',
        'retreat',
      }.contains(fn);
      return ScriptBlock(
        BlockKind.variable,
        loop?.key ??
            (hasTarget
                ? 'target'
                : enemy
                ? (fn == 'damage' ? 'enemyHQ' : 'target')
                : kind == CardKind.order
                ? 'hq'
                : 'self'),
      );
    }
    return switch (type) {
      ScriptType.text => ScriptBlock(BlockKind.text, '文字'),
      ScriptType.flag => ScriptBlock(BlockKind.flag, 'true'),
      ScriptType.side ||
      ScriptType.holder => ScriptBlock(BlockKind.variable, 'me'),
      ScriptType.group => ScriptBlock(BlockKind.variable, 'enemies'),
      _ => ScriptBlock(BlockKind.number, fn == 'at' ? '0' : '1'),
    };
  }

  late final _used = {
    for (final b in doc.root.walk) ...[
      b.value,
      b.name,
      ...b.parameters.map((p) => p.name),
    ],
  };

  String unique(String stem) {
    final used = _used;
    if (!used.contains(stem)) return stem;
    var n = 2;
    while (used.contains('$stem$n')) {
      n++;
    }
    return '$stem$n';
  }

  ScriptBlock event(String symbol) => ScriptBlock.full(
    BlockKind.event,
    value: symbol,
    name: symbol == 'signal'
        ? (references(ScriptRefType.signal, '').firstOrNull ?? '信号')
        : '',
    body: [
      if (ScriptApi.queries.contains(symbol))
        ScriptBlock(BlockKind.result, '', [
          symbol == 'entry'
              ? ScriptBlock(BlockKind.number, '0')
              : ScriptBlock(BlockKind.variable, 'value'),
        ]),
    ],
  );

  Iterable<String> get events => ScriptApi.names.where(
    (e) =>
        kind == null ||
        (!ScriptApi.keywordEvents.contains(e) && CardScript.allows(kind!, e)),
  );

  Iterable<BlockChoice> headers() sync* {
    for (final e in events) {
      if (ScriptApi.queries.contains(e) &&
          doc.declarations.any(
            (b) => b.kind == BlockKind.event && b.value == e,
          )) {
        continue;
      }
      final hint = ScriptApi.specialEvents[e] ?? eventTitle(e);
      yield BlockChoice(
        'on-$e',
        eventTitle(e),
        BlockGroup.event,
        event(e),
        hint,
      );
    }
    if ((kind == CardKind.order || kind?.isUnit == true) &&
        !doc.declarations.any((b) => b.kind == BlockKind.target)) {
      yield BlockChoice(
        'target',
        '手选目标',
        BlockGroup.event,
        ScriptBlock(BlockKind.target, 'enemy'),
        '打出时手选单位或总部，可加过滤条件',
      );
    }
    yield BlockChoice(
      'function',
      '定义函数',
      BlockGroup.function,
      ScriptBlock(BlockKind.function, unique('新函数')),
      '设置参数、类型和返回值，在不同事件里调用',
    );
    yield note;
  }

  BlockChoice get note => BlockChoice(
    'comment',
    '注释',
    BlockGroup.note,
    ScriptBlock.full(BlockKind.comment, name: '//', value: ' 备注'),
    '注释不会参与对局',
  );
}

extension BlockChoices on BlockCatalog {
  Iterable<BlockChoice> statements(BlockSlot slot) sync* {
    final scope = doc.scope(slot);
    if (!scope.pure) {
      for (final name in ScriptApi.functions.keys) {
        final api = ScriptApi.functions[name]!;
        if (api.result != ScriptType.nothing && api.pure) continue;
        if (scope.header?.kind == BlockKind.event) {
          if (name == 'cancel' &&
              !const {
                'enemyPlay',
                'enemyAttack',
              }.contains(scope.header!.value)) {
            continue;
          }
          if (name == 'redirect' && scope.header!.value != 'beforeHqHurt') {
            continue;
          }
        }
        yield _call(name, scope, statement: true);
      }
    }
    for (final f in doc.functions.values) {
      if (f == scope.header) continue;
      yield _call(f.value, scope, statement: true);
    }
    yield BlockChoice(
      'if',
      '如果',
      BlockGroup.flow,
      ScriptBlock(BlockKind.branch, '', [defaultValue(ScriptType.flag)]),
      '根据条件执行，可添加否则分支',
    );
    yield BlockChoice(
      'if-else',
      '如果 / 否则',
      BlockGroup.flow,
      ScriptBlock.full(
        BlockKind.branch,
        inputs: [defaultValue(ScriptType.flag)],
        hasElse: true,
      ),
      '根据条件从两组动作中选择一组',
    );
    yield BlockChoice(
      'each',
      '遍历单位',
      BlockGroup.flow,
      ScriptBlock.full(
        BlockKind.each,
        name: unique('单位'),
        inputs: [defaultValue(ScriptType.group)],
      ),
      '对列表中每一个单位执行同一组动作',
    );
    yield BlockChoice(
      'repeat',
      '重复',
      BlockGroup.flow,
      ScriptBlock(BlockKind.repeat, '', [ScriptBlock(BlockKind.number, '2')]),
      '重复执行一组动作，最多 64 次',
    );
    if (scope.inLoop) {
      yield BlockChoice(
        'break',
        '退出循环',
        BlockGroup.flow,
        ScriptBlock(BlockKind.stop),
        '终止当前循环',
      );
      yield BlockChoice(
        'continue',
        '跳过本轮',
        BlockGroup.flow,
        ScriptBlock(BlockKind.next),
        '直接开始下一轮',
      );
    }
    final returns = scope.result != ScriptType.nothing;
    yield BlockChoice(
      'return',
      returns ? '返回${scope.result.caption}' : '提前结束',
      BlockGroup.flow,
      ScriptBlock(BlockKind.result, '', [
        if (returns) defaultValue(scope.result),
      ]),
      '结束本次事件或函数',
    );
    for (final op in ['let', 'var']) {
      final mutable = op == 'var';
      yield BlockChoice(
        op,
        mutable ? '定义变量' : '定义常量',
        BlockGroup.data,
        ScriptBlock.full(
          BlockKind.bind,
          value: op,
          name: unique(mutable ? '数值' : '常量'),
          inputs: [defaultValue(ScriptType.number)],
        ),
        mutable ? '保存一个局部值，之后可以更改' : '保存一个只读局部值',
      );
    }
    for (final target in scope.writable) {
      yield BlockChoice(
        'assign-$target',
        '修改 $target',
        BlockGroup.data,
        ScriptBlock.full(
          BlockKind.assign,
          value: '=',
          name: target,
          inputs: [defaultValue(scope.typeOf(target))],
        ),
        '重新赋值或进行增减运算',
      );
    }
    yield note;
  }

  BlockChoice _call(
    String name,
    BlockScope scope, {
    bool statement = false,
    ScriptBlock? wrap,
  }) {
    final builtin = ScriptApi.functions[name];
    final custom = doc.functions[name];
    final args = custom == null
        ? builtin!.parameters.take(builtin.parameters.length - builtin.optional)
        : custom.parameters.map((p) => p.type);
    // Retain the subtree in the first compatible input, but never turn
    // arbitrary expressions into a literal resource ID.
    final current = wrap == null ? null : doc.output(wrap, scope);
    final into = current == null
        ? null
        : args.indexed
              .where(
                (pair) =>
                    pair.$2.accepts(current) &&
                    !(builtin?.ref != null && builtin!.refIndex == pair.$1),
              )
              .firstOrNull
              ?.$1;
    final call = ScriptBlock(BlockKind.call, name, [
      for (final (i, type) in args.indexed)
        if (i == into)
          wrap!
        else
          defaultValue(type, fn: name, index: i, scope: scope),
    ]);
    return BlockChoice(
      'call-$name',
      BlockCatalog.calls[name] ?? name,
      BlockCatalog.groupOf(name),
      statement ? ScriptBlock(BlockKind.evaluate, '', [call]) : call,
      builtin?.help ?? '自定义函数 · ${custom!.result.caption}',
    );
  }

  Iterable<BlockChoice> values(BlockSlot slot, {bool all = false}) sync* {
    final scope = doc.scope(slot);
    final expected = doc.expected(slot);
    final ref = doc.reference(slot);
    if (ref != null) {
      for (final id in references(ref, slot.parent.value)) {
        yield BlockChoice(
          'ref-$id',
          referenceTitle(ref, id),
          BlockGroup.data,
          ScriptBlock(BlockKind.text, id),
          id,
        );
      }
      return;
    }
    bool wants(ScriptType type) =>
        type != ScriptType.nothing &&
        (all || expected.accepts(type) || type == ScriptType.any);
    if (wants(ScriptType.number)) {
      yield BlockChoice(
        'number',
        '整数',
        BlockGroup.data,
        defaultValue(ScriptType.number),
        '固定数值，允许负数',
      );
    }
    if (wants(ScriptType.flag)) {
      for (final yes in [true, false]) {
        yield BlockChoice(
          'flag-$yes',
          yes ? '真' : '假',
          BlockGroup.logic,
          ScriptBlock(BlockKind.flag, '$yes'),
          '布尔条件',
        );
      }
    }
    if (wants(ScriptType.text)) {
      yield BlockChoice(
        'text',
        '文字',
        BlockGroup.data,
        defaultValue(ScriptType.text),
        '自定义文字，最多 128 个字符',
      );
    }
    for (final v in scope.locals.entries) {
      if (wants(v.value.type)) {
        yield BlockChoice(
          'local-${v.key}',
          v.key,
          BlockGroup.data,
          ScriptBlock(BlockKind.variable, v.key),
          '局部${v.value.type.caption}',
        );
      }
    }
    for (final e in ScriptApi.variables.entries) {
      if (!wants(e.value)) continue;
      if (scope.header?.value == 'entry' &&
          const {
            'turn',
            'active',
            'source',
            'target',
            'playedId',
            'playedKind',
          }.contains(e.key)) {
        continue;
      }
      yield BlockChoice(
        'variable-${e.key}',
        BlockCatalog.variables[e.key] ?? e.key,
        BlockGroup.data,
        ScriptBlock(BlockKind.variable, e.key),
        ScriptHelp.names[e.key] ?? e.value.caption,
      );
    }
    for (final (receiver, props) in ScriptApi.properties.entries.map(
      (e) => (e.key, e.value),
    )) {
      for (final p in props.entries) {
        if (!wants(p.value)) continue;
        if (scope.header?.value == 'entry' &&
            receiver == ScriptType.side &&
            !const {'other', 'units', 'hq', 'front'}.contains(p.key)) {
          continue;
        }
        final current = slot.siblings[slot.index];
        final target = doc.output(current, scope) == receiver
            ? current
            : defaultValue(receiver, scope: scope);
        yield BlockChoice(
          'member-${receiver.label}-${p.key}',
          '${receiver.caption} · ${property(p.key, receiver)}',
          BlockGroup.data,
          ScriptBlock(BlockKind.member, p.key, [target]),
          ScriptHelp.properties[p.key] ?? p.key,
        );
      }
    }
    final current = slot.siblings[slot.index];
    final actual = doc.output(current, scope);
    if (current.kind == BlockKind.binary) {
      final left = doc.output(current.inputs.first, scope);
      final right = doc.output(current.inputs.last, scope);
      for (final e in BlockCatalog.operators.entries) {
        if (e.key == current.value) continue;
        final fits = switch (e.key) {
          '==' || '!=' => left == right && left != ScriptType.group,
          '&&' || '||' => left == ScriptType.flag && right == left,
          _ => left == ScriptType.number && right == left,
        };
        if (!fits) continue;
        final replaced = current.copyWith(value: e.key);
        if (wants(doc.output(replaced, scope))) {
          yield BlockChoice(
            'operator-${e.key}',
            '改为  A  ${e.value}  B',
            BlockGroup.logic,
            replaced,
            '只替换运算符，保留左右两项',
          );
        }
      }
    }
    for (final op in BlockCatalog.operators.keys) {
      final logical = op == '&&' || op == '||';
      final compare = op == '==' || op == '!=';
      final type = logical
          ? ScriptType.flag
          : compare && actual != ScriptType.group && actual != ScriptType.any
          ? actual
          : ScriptType.number;
      final expr = ScriptBlock(BlockKind.binary, op, [
        type == actual ? current : defaultValue(type),
        defaultValue(type),
      ]);
      if (wants(doc.output(expr, scope))) {
        yield BlockChoice(
          'op-$op',
          'A  ${BlockCatalog.operators[op]}  B',
          BlockGroup.logic,
          expr,
          logical
              ? '组合两个条件'
              : compare
              ? '比较同一类型的值'
              : '整数运算或比较',
        );
      }
    }
    for (final op in ['!', '-']) {
      final type = op == '!' ? ScriptType.flag : ScriptType.number;
      if (wants(type)) {
        yield BlockChoice(
          'unary-$op',
          op == '!' ? '取反' : '取负数',
          BlockGroup.logic,
          ScriptBlock(BlockKind.unary, op, [
            doc.output(current, scope) == type ? current : defaultValue(type),
          ]),
          op == '!' ? '真变假，假变真' : '正负号互换',
        );
      }
    }
    for (final e in ScriptApi.functions.entries) {
      if (wants(e.value.result) && (!scope.pure || e.value.pure)) {
        yield _call(e.key, scope, wrap: current);
      }
    }
    for (final f in doc.functions.values) {
      if (f != scope.header && wants(f.result)) {
        yield _call(f.value, scope, wrap: current);
      }
    }
  }
}
