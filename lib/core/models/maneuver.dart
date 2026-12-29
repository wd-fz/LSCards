import '../tcte/nodes.dart';
import 'types.dart';

/// Built-in rules for effects beyond the stateless TCTE vocabulary.
/// Serialized by name, never by ordinal. No executable code comes from a pack.
enum Maneuver {
  firepower,
  speed,
  will,
  sunan,
  sacrifice,
  spark,
  international,
  subvert,
  siege,
  pak,
  intelligence,
  partisan,
  militia,
  incident,
  feint,
  wave,
  wuhan,
  martyr,
  base,
  bayonet,
  august,
  unite,
  wall,
  loyalty,
  firstArmy,
  light35,
  alliance,
  mao,
  youth,
  solidarity,
  brother,
  redWill,
  endless,
  pact,
  production,
  enlist,
  rail,
  azure,
  archive,
  research,
  hurrah,
  people,
  pat,
  yellowRiver,
  cadre,
  supervisor,
  supportML,
  mines,
  awaken,
  pk36,
  redGuard,
  tigers,
  warehouse,
  mountainGun,
  thousand,
  sabre, // 1.11 used a random roll and recorded no choice.
  sabreChoice,
  liaison,
  howitzer,
  raid,
  wolf,
  sichuan,
  liu,
  guangxi,
  yunnan,
  mu,
  wang,
  purge,
  conference,
  flood,
  war,
  fireOnMe,
  victory,
  distance,
  zhang,
  parity,
  blue,
  quiet,
  tooth,
  peoplesWar,
  cheer,
  light,
  guerrilla,
  retaliate,
  hundred,
  academy,
  katyusha,
  kid,
  unity,
  american,
  inch,
  iSix,
  spy,
  german,
  curve,
  armed,
  wan,
  yangtze,
  division74,
  division511,
  puppet,
  nation,
  rise,
  chennault,
  b24d,
  b24j,
  b29,
  sphere,
  joint,
  is2,
  tunnel,
  expanded,
  advanced,
  sunset,
  untilEnd,
  zhou,
  longWar,
  united,
  allied,
  reinforce,
  kvStudy,
  yamamoto,
}

enum SabreChoice { guard, armor, attack }

extension ManeuverTarget on Maneuver {
  /// References in the pre-script rule set (including searches, buffs and
  /// triggers on cards that do not themselves carry a stack). New cards use
  /// the compiler's reference table, never another list of card names.
  bool get usesResistance => const {
    Maneuver.american,
    Maneuver.armed,
    Maneuver.cheer,
    Maneuver.chennault,
    Maneuver.firstArmy,
    Maneuver.hurrah,
    Maneuver.iSix,
    Maneuver.incident,
    Maneuver.kid,
    Maneuver.light,
    Maneuver.mao,
    Maneuver.militia,
    Maneuver.pk36,
    Maneuver.redGuard,
    Maneuver.spy,
    Maneuver.sunan,
    Maneuver.supervisor,
    Maneuver.wan,
    Maneuver.wolf,
    Maneuver.yellowRiver,
  }.contains(this);

  bool supportedBy(bool Function(String) contains) =>
      (this == Maneuver.liaison ||
          this == Maneuver.yamamoto ||
          contains('china.hq')) &&
      dependencies.every(contains);

  bool accepts(CardKind kind) => switch (this) {
    Maneuver.alliance ||
    Maneuver.parity ||
    Maneuver.blue ||
    Maneuver.quiet ||
    Maneuver.tooth ||
    Maneuver.zhou => kind == CardKind.counter,
    Maneuver.sunan ||
    Maneuver.pak ||
    Maneuver.intelligence ||
    Maneuver.partisan ||
    Maneuver.militia ||
    Maneuver.firstArmy ||
    Maneuver.light35 ||
    Maneuver.pat ||
    Maneuver.cadre ||
    Maneuver.supervisor ||
    Maneuver.supportML ||
    Maneuver.pk36 ||
    Maneuver.redGuard ||
    Maneuver.tigers ||
    Maneuver.warehouse ||
    Maneuver.mountainGun ||
    Maneuver.thousand ||
    Maneuver.sabre ||
    Maneuver.sabreChoice ||
    Maneuver.liaison ||
    Maneuver.howitzer ||
    Maneuver.wolf ||
    Maneuver.sichuan ||
    Maneuver.liu ||
    Maneuver.guangxi ||
    Maneuver.yunnan ||
    Maneuver.mu ||
    Maneuver.katyusha ||
    Maneuver.kid ||
    Maneuver.american ||
    Maneuver.iSix ||
    Maneuver.german ||
    Maneuver.armed ||
    Maneuver.division74 ||
    Maneuver.division511 ||
    Maneuver.puppet ||
    Maneuver.b24d ||
    Maneuver.b24j ||
    Maneuver.b29 ||
    Maneuver.is2 => kind.isUnit,
    _ => kind == CardKind.order,
  };

  List<String> get dependencies => switch (this) {
    // Azure only compares an ID in hand. Japan need not be installed.
    Maneuver.azure => const [],
    Maneuver.liaison => const ['japan.smoke', 'japan.map', 'japan.ammo'],
    Maneuver.international => const ['china.sphere'],
    Maneuver.subvert => const ['china.puppet'],
    Maneuver.wave => const ['china.militia'],
    Maneuver.light35 => const ['china.joint'],
    Maneuver.brother => const ['china.kv', 'china.is2', 'china.reinforce'],
    Maneuver.redWill => const ['china.is2'],
    Maneuver.pact => const ['china.allied'],
    Maneuver.enlist => const ['china.militia'],
    Maneuver.research => const ['china.tunnel', 'china.expanded'],
    Maneuver.pat => const ['china.defender'],
    Maneuver.yellowRiver => const ['china.pat'],
    Maneuver.awaken => const ['china.longWar', 'china.zhou', 'china.united'],
    Maneuver.tigers => const ['china.chennault', 'china.horse'],
    Maneuver.wang => const ['china.puppet'],
    Maneuver.guerrilla => const ['china.partisan'],
    Maneuver.retaliate => const ['china.puppet'],
    Maneuver.academy => const ['china.zhou', 'china.partisan'],
    Maneuver.american => const ['china.wei'],
    Maneuver.german => const [
      'china.panzer',
      'china.panther',
      'china.kvStudy',
      'china.kvUpgrade',
    ],
    Maneuver.curve => const ['china.puppet'],
    Maneuver.yangtze => const ['china.militia'],
    Maneuver.division74 => const ['china.t34', 'china.wave'],
    Maneuver.chennault => const ['china.b24d', 'china.b24j', 'china.b29'],
    Maneuver.expanded => const ['china.communism', 'china.advanced'],
    Maneuver.advanced => const ['china.sunset', 'china.untilEnd'],
    Maneuver.zhou => const ['china.intelligence'],
    Maneuver.reinforce => const ['china.t34'],
    Maneuver.kvStudy => const ['china.kv'],
    _ => const [],
  };
  Selector? get selector => switch (this) {
    Maneuver.sacrifice ||
    Maneuver.peoplesWar ||
    Maneuver.distance => const Selector(Target.manual, side: Allegiance.ally),
    Maneuver.wan => const Selector(
      Target.manual,
      side: Allegiance.ally,
      includeHq: true,
    ),
    Maneuver.spark ||
    Maneuver.sichuan ||
    Maneuver.siege ||
    Maneuver.b24j => const Selector(Target.manual, side: Allegiance.enemy),
    Maneuver.loyalty || Maneuver.sunset => const Selector(
      Target.manual,
      kind: CardKind.headquarters,
      includeHq: true,
    ),
    Maneuver.archive => const Selector(
      Target.manual,
      side: Allegiance.enemy,
      includeHq: true,
    ),
    Maneuver.joint => const Selector(
      Target.manual,
      side: Allegiance.ally,
      kind: CardKind.tank,
    ),
    Maneuver.pak ||
    Maneuver.youth ||
    Maneuver.supportML ||
    Maneuver.raid ||
    Maneuver.guangxi ||
    Maneuver.light => const Selector(Target.manual),
    _ => null,
  };
}
