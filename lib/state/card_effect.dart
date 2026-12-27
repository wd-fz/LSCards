import '../core/core.dart';
import 'battle_cue.dart';

/// The weapon (printed kind), illustration theme and footprint are independent.
/// Only presentation uses the localized title. It never seeds gameplay RNG.
enum Motif {
  blade,
  rockets,
  marksman,
  machineGun,
  lightning,
  frost,
  fire,
  smoke,
  gale,
  torpedo,
  flak,
  sortie,
  sunset,
  flood,
  mines,
  searchlight,
  radar,
  intercept,
  bombard,
  reinforce,
  repair,
  supply,
  plan,
  fortify,
  rally,
  advance,
  weapon,
}

final class CardEffect {
  const CardEffect(this.motif, this.seed, {this.area = false});

  final Motif motif;
  final int seed;
  final bool area;

  static CardEffect? of(BattleCue cue, String Function(String) name) {
    final card = cue.card;
    if (card == null) return null;
    final title = name(card.id);
    final seed = title.codeUnits.fold(0, (s, n) => (s * 31 + n) % 65521);
    final attack = cue.event.type == EventType.attack || cue.returning;
    final area =
        !attack &&
        !cue.interrupted &&
        (cue.affected.length > 1 || _area(card, cue.event.type));
    return CardEffect(_motif(card, title), seed, area: area);
  }

  static bool _area(CardDef card, EventType event) {
    final trigger = switch (event) {
      EventType.deploy || EventType.order => Trigger.deploy,
      EventType.advance => Trigger.enterFront,
      EventType.death => Trigger.death,
      _ => null,
    };
    if (card.abilities.any(
      (a) =>
          (trigger == null || a.trigger.respondsTo(trigger)) &&
          a.effects.any(
            (e) =>
                e.selector.target == Target.allAllies ||
                e.selector.target == Target.allEnemies ||
                e.scope == ConvertScope.formation ||
                e.type == EffectType.summon && e.amount > 1,
          ),
    )) {
      return true;
    }
    if (card.kind.isUnit) {
      return event == EventType.deploy &&
          const {
            Maneuver.warehouse,
            Maneuver.wolf,
            Maneuver.wang,
          }.contains(card.maneuver);
    }
    return card.clearsBoard ||
        const {
          Maneuver.war,
          Maneuver.yamamoto,
          Maneuver.united,
          Maneuver.yangtze,
          Maneuver.cheer,
          Maneuver.will,
          Maneuver.hundred,
          Maneuver.wave,
          Maneuver.firepower,
          Maneuver.unity,
          Maneuver.solidarity,
          Maneuver.unite,
        }.contains(card.maneuver);
  }

  // Special rules also work on captured copies and in translated packs.
  static const _signature = {
    Maneuver.sabreChoice: Motif.blade,
    Maneuver.sabre: Motif.blade,
    Maneuver.bayonet: Motif.blade,
    Maneuver.katyusha: Motif.rockets,
    Maneuver.azure: Motif.flak,
    Maneuver.war: Motif.rally,
    Maneuver.sunset: Motif.sunset,
    Maneuver.flood: Motif.flood,
    Maneuver.yellowRiver: Motif.flood,
    Maneuver.yamamoto: Motif.sortie,
    Maneuver.mines: Motif.mines,
    Maneuver.blue: Motif.flak,
    Maneuver.quiet: Motif.intercept,
    Maneuver.fireOnMe: Motif.bombard,
    Maneuver.united: Motif.rally,
    Maneuver.tigers: Motif.gale,
    Maneuver.untilEnd: Motif.fire,
    Maneuver.yangtze: Motif.reinforce,
    Maneuver.liaison: Motif.radar,
    Maneuver.intelligence: Motif.radar,
    Maneuver.chennault: Motif.plan,
    Maneuver.awaken: Motif.plan,
  };

  static final _names = <RegExp, Motif>{
    RegExp('大刀|白刃|刺刀|剑|斩'): Motif.blade,
    RegExp('火箭|卡秋莎|飞弹'): Motif.rockets,
    RegExp('狙击|射手|猎手|猎人|穿甲|校准'): Motif.marksman,
    RegExp('机枪|速射|双联'): Motif.machineGun,
    RegExp('闪电|雷电|滚雷|霹雳'): Motif.lightning,
    RegExp('防空|高射|空网'): Motif.flak,
    RegExp('决堤|泄洪|洪水|开闸|海啸|破浪|渡江'): Motif.flood,
    RegExp('地雷|水雷|绊线|陷阱|伏兵|伏击|路障|铁丝网'): Motif.mines,
    RegExp('探照|照明|灯塔|灯火|观察哨|搜捕|警戒'): Motif.searchlight,
    RegExp('干扰|截获|密电|监听|静默|窃听|频段'): Motif.intercept,
    RegExp('侦察|预警|电报|通信|信号|斥候|雷达|间谍|谍报|情报|译电'): Motif.radar,
    RegExp('雷击机|鱼雷|舰攻'): Motif.torpedo,
    RegExp('空袭|护航|升空|夜航|机出击|飞越'): Motif.sortie,
    RegExp('开炮|齐射|舰炮|炮位|火网|弹幕|爆破|炸|奇袭|击穿'): Motif.bombard,
    RegExp('医疗|药箱|抢修|救护|救援|休整|焊接|机修'): Motif.repair,
    RegExp('补给|补充|军列|补给队|运补|空投|运输|货运|加油|油车|物资|驮运|生产|扩产|油田|车队|卸货'): Motif.supply,
    RegExp('研发|研究|地图|计划|改造|改装|草案|参谋|图纸|管制|会议|动员令'): Motif.plan,
    RegExp('烟|雾|潜入|遮蔽|诱饵|伪装|伪目标|尘沙|沙暴'): Motif.smoke,
    RegExp('冰|雪|霜|寒|极夜'): Motif.frost,
    RegExp('火|焰|燃|焚|熔|烬|赤砂|淬'): Motif.fire,
    RegExp('疾风|飓风|旋风|狂风|隼|疾驰|速度'): Motif.gale,
    RegExp('增援|征调|接应|接驳|支援|参军|民兵|兵团'): Motif.reinforce,
    RegExp('加固|工事|屏障|掩体|防线|长城|壁垒|守备|守卫|巩固|阵地|护盾|钢板'): Motif.fortify,
    RegExp('旗|誓|团结|集结|意志|万岁|协同|合作|盟约|抗战|大会战|齐心'): Motif.rally,
    RegExp('突击|冲锋|推进|迂回|撤离|突围|反攻|进军|行军|前进'): Motif.advance,
  };

  static Motif _motif(CardDef c, String name) {
    final signature = _signature[c.maneuver];
    if (signature != null) return signature;
    for (final entry in _names.entries) {
      if (entry.key.hasMatch(name)) return entry.value;
    }
    if (c.kind.isUnit) {
      if (c.traits.contains(Trait.smoke)) return Motif.smoke;
      if (c.traits.contains(Trait.guard)) return Motif.fortify;
      if (c.traits.contains(Trait.blitz)) return Motif.advance;
      return Motif.weapon;
    }
    for (final e in c.effects) {
      switch (e.type) {
        case EffectType.cancel ||
            EffectType.pin ||
            EffectType.suppress ||
            EffectType.control:
          return Motif.intercept;
        case EffectType.intel:
          return Motif.radar;
        case EffectType.damage ||
            EffectType.barrage ||
            EffectType.destroy ||
            EffectType.destroyCapacity:
          return Motif.bombard;
        case EffectType.heal:
          return Motif.repair;
        case EffectType.summon:
          return Motif.reinforce;
        case EffectType.draw ||
            EffectType.credits ||
            EffectType.capacity ||
            EffectType.filledCapacity:
          return Motif.supply;
        case EffectType.grant || EffectType.immunity:
          return Motif.fortify;
        case EffectType.convert:
          return Motif.plan;
        case EffectType.recall || EffectType.retreat:
          return Motif.advance;
        default:
          return Motif.rally;
      }
    }
    return c.kind == CardKind.counter ? Motif.intercept : Motif.rally;
  }
}
