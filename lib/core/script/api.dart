part of 'language.dart';

enum ScriptType {
  number('int'),
  flag('bool'),
  text('text'),
  unit('unit'),
  side('player'),
  group('units'),
  nothing('void'),
  any('any'),
  holder('owner');

  const ScriptType(this.label);
  final String label;
  bool accepts(ScriptType other) =>
      this == other ||
      this == any && other != nothing ||
      this == holder && (other == unit || other == side);
}

/// This table drives type checking, completion and the public API reference.
/// No call is available by reflection. Arguments containing ids are literals
/// so that renaming, dependency checks and card sharing cannot miss them.
final class ScriptBuiltin {
  const ScriptBuiltin(
    this.result,
    this.parameters,
    this.help, {
    this.pure = true,
    this.optional = 0,
    this.ref,
    this.refIndex = 1,
  });
  final ScriptType result;
  final List<ScriptType> parameters;
  final String help;
  final bool pure;
  final int optional, refIndex;
  final ScriptRefType? ref;

  String signature(String name) {
    final args = [
      for (final (i, type) in parameters.indexed)
        type.label + (i >= parameters.length - optional ? '?' : ''),
    ].join(', ');
    return '$name($args)${result == _v ? '' : ' → ${result.label}'}';
  }
}

const _i = ScriptType.number;
const _b = ScriptType.flag;
const _s = ScriptType.text;
const _u = ScriptType.unit;
const _p = ScriptType.side;
const _g = ScriptType.group;
const _v = ScriptType.nothing;
const _owner = ScriptType.holder;
const _key = ScriptRefType.keyword;
const _state = ScriptRefType.state;

abstract final class ScriptApi {
  static const variables = <String, ScriptType>{
    'me': _p,
    'foe': _p,
    'active': _p,
    'self': _u,
    'target': _u,
    'source': _u,
    'hq': _u,
    'enemyHQ': _u,
    'none': _u,
    'allies': _g,
    'others': _g,
    'enemies': _g,
    'board': _g,
    'value': _i,
    'level': _i,
    'turn': _i,
    'cardId': _s,
    'playedId': _s,
    'playedKind': _s,
    'event': _s,
  };
  static const properties = {
    _u: <String, ScriptType>{
      'attack': _i,
      'defense': _i,
      'health': _i,
      'maxDefense': _i,
      'cost': _i,
      'operation': _i,
      'armor': _i,
      'uid': _i,
      'slot': _i,
      'owner': _p,
      'kind': _s,
      'id': _s,
      'nation': _s,
      'front': _b,
      'wounded': _b,
      'alive': _b,
      'fresh': _b,
      'suppressed': _b,
      'pinned': _b,
      'hq': _b,
      'air': _b,
      'ground': _b,
      'immune': _b,
    },
    _p: <String, ScriptType>{
      'credits': _i,
      'slots': _i,
      'handSize': _i,
      'deckSize': _i,
      'losses': _i,
      'lostSlots': _i,
      'front': _b,
      'hq': _u,
      'units': _g,
      'other': _p,
      'nation': _s,
    },
    _g: <String, ScriptType>{'length': _i, 'empty': _b},
  };
  static const queries = {'price', 'entry', 'incoming'};
  static const keywordEvents = {'activate', 'stacksChanged'};
  static const specialEvents = {
    'price': '手牌费用，返回新费用',
    'entry': '入场前，返回防御变化。负数为无视重甲的自伤',
    'incoming': '受到伤害前，返回实际承受的伤害',
    'activate': '被脚本主动触发的词条',
    'stacksChanged': '此词条在场上增减时，level 是新层数，value 是实际变化量，移除时 level 为 0',
    'signal': '收到己方脚本发出的同名信号',
  };
  static final names = <String>{
    for (final t in Trigger.values)
      if (t != Trigger.passive && t != Trigger.refill && t != Trigger.capture)
        t.name,
    ...specialEvents.keys,
  };
  static const targets = <String, Selector>{
    'enemy': Selector(Target.manual, side: Allegiance.enemy),
    'ally': Selector(Target.manual, side: Allegiance.ally),
    'unit': Selector(Target.manual),
    'enemyAll': Selector(
      Target.manual,
      side: Allegiance.enemy,
      includeHq: true,
    ),
    'allyAll': Selector(Target.manual, side: Allegiance.ally, includeHq: true),
    'any': Selector(Target.manual, includeHq: true),
  };
  static const functions = <String, ScriptBuiltin>{
    'min': ScriptBuiltin(_i, [_i, _i], '取较小的数'),
    'max': ScriptBuiltin(_i, [_i, _i], '取较大的数'),
    'abs': ScriptBuiltin(_i, [_i], '取绝对值'),
    'clamp': ScriptBuiltin(_i, [_i, _i, _i], '将第一个数限制在后两个数之间'),
    'at': ScriptBuiltin(_u, [_g, _i], '取列表中指定位置的单位。从 0 开始，越界为 none'),
    'adjacent': ScriptBuiltin(_b, [_u, _u], '两个单位是否相邻'),
    'neighbors': ScriptBuiltin(_g, [_u], '相邻的己方单位，不含总部'),
    'has': ScriptBuiltin(_b, [_u, _s], '是否有指定编号的词条', ref: _key),
    'stacks': ScriptBuiltin(_i, [_u, _s], '读取词条层数，没有时为 0', ref: _key),
    'count': ScriptBuiltin(_i, [_g, _s], '统计带指定词条的单位数', ref: _key),
    'get': ScriptBuiltin(_i, [_owner, _s], '读取玩家或单位计数，默认 0', ref: _state),
    'roll': ScriptBuiltin(_i, [_i], '从 0 到参数减 1 取随机整数。非正参数返回 0', pure: false),
    'pick': ScriptBuiltin(_u, [_g], '随机选一个单位，空列表返回 none', pure: false),
    'shuffle': ScriptBuiltin(_g, [_g], '将单位列表随机排序，保留原列表', pure: false),
    'set': ScriptBuiltin(
      _v,
      [_owner, _s, _i],
      '写入玩家或单位计数，范围 0 至 999',
      pure: false,
      ref: _state,
    ),
    'add': ScriptBuiltin(
      _v,
      [_owner, _s, _i],
      '增减玩家或单位计数',
      pure: false,
      ref: _state,
    ),
    'damage': ScriptBuiltin(_v, [_u, _i], '造成指定数值的能力伤害', pure: false),
    'blast': ScriptBuiltin(_v, [_g, _i], '对列表中的单位同时造成伤害', pure: false),
    'destroy': ScriptBuiltin(_v, [_u], '摧毁单位，触发亡计', pure: false),
    'heal': ScriptBuiltin(_v, [_u, _i], '增加单位或总部防御，允许突破初始值', pure: false),
    'buff': ScriptBuiltin(_v, [_u, _i, _i], '调整攻击与防御，允许负值及超出初始防御', pure: false),
    'setAttack': ScriptBuiltin(_v, [_u, _i], '将单位攻击设为指定值', pure: false),
    'setDefense': ScriptBuiltin(
      _v,
      [_u, _i],
      '将单位或总部防御设为指定值，降至 0 会被击毁',
      pure: false,
    ),
    'setOperation': ScriptBuiltin(_v, [_u, _i], '将单位行动费用设为指定值', pure: false),
    'control': ScriptBuiltin(_v, [_u], '在战线允许时获得敌方单位的控制权', pure: false),
    'convert': ScriptBuiltin(
      _v,
      [_u, _s],
      '将场上单位转换为指定单位，不触发部署或亡计',
      pure: false,
      ref: ScriptRefType.unit,
    ),
    'link': ScriptBuiltin(_v, [_u, _i], '与另一个友方单位钳击，各增加指定攻击力', pure: false),
    'suppress': ScriptBuiltin(_v, [_u], '抑制单位，清除附加能力与词条', pure: false),
    'pin': ScriptBuiltin(_v, [_u], '压制单位', pure: false),
    'recall': ScriptBuiltin(_v, [_u], '将单位移回手牌', pure: false),
    'retreat': ScriptBuiltin(_v, [_u], '令前线单位撤退', pure: false),
    'ready': ScriptBuiltin(_v, [_u], '使单位可以行动', pure: false),
    'immune': ScriptBuiltin(_v, [_u], '使单位获得免疫', pure: false),
    'grant': ScriptBuiltin(
      _v,
      [_u, _s, _i],
      '赋予或叠加词条，省略数量时为 1',
      pure: false,
      ref: _key,
      optional: 1,
    ),
    'remove': ScriptBuiltin(
      _v,
      [_u, _s, _i],
      '移除指定层数的词条，省略数量时全部移除',
      pure: false,
      ref: _key,
      optional: 1,
    ),
    'activate': ScriptBuiltin(
      _v,
      [_u, _s],
      '令目标现有的词条响应 activate 或再次结算入场变化',
      pure: false,
      ref: _key,
    ),
    'summon': ScriptBuiltin(
      _u,
      [_p, _s],
      '召唤单位至支援线，返回单位或 none',
      pure: false,
      ref: ScriptRefType.unit,
    ),
    'create': ScriptBuiltin(
      _v,
      [_p, _s],
      '将指定牌加入手牌',
      pure: false,
      ref: ScriptRefType.card,
    ),
    'shuffleIn': ScriptBuiltin(
      _v,
      [_p, _s],
      '将指定牌洗入牌库',
      pure: false,
      ref: ScriptRefType.card,
    ),
    'draw': ScriptBuiltin(_v, [_p, _i], '抽牌，最多 9 张', pure: false),
    'discard': ScriptBuiltin(_v, [_p], '随机弃一张手牌', pure: false),
    'credits': ScriptBuiltin(_v, [_p, _i], '增减指挥点，独立于点槽，最多 24 点', pure: false),
    'slots': ScriptBuiltin(_v, [_p, _i], '增加空点槽或摧毁点槽', pure: false),
    'filledSlots': ScriptBuiltin(_v, [_p, _i], '增加并填满新点槽', pure: false),
    'intel': ScriptBuiltin(_v, [_p, _i], '侦察对方手牌', pure: false),
    'cancel': ScriptBuiltin(_v, [], '反制取消敌方打出或攻击', pure: false),
    'redirect': ScriptBuiltin(_v, [], '反制将本次总部伤害转向对面', pure: false),
    'emit': ScriptBuiltin(
      _v,
      [_s, _i],
      '向友方场上单位和总部发送自定义信号和数值',
      pure: false,
      ref: ScriptRefType.signal,
      refIndex: 0,
    ),
    'trace': ScriptBuiltin(_v, [ScriptType.any], '仅在本地试算中显示表达式的值', pure: false),
  };
}
