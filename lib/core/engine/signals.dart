part of 'engine.dart';

extension _Signals on _Resolution {
  void moraleHit(Side side, int cost) {
    player(side, s.player(side).copyWith(morale: cost));
    events.add(GameEvent(EventType.morale, side: side, value: cost));
    hits([(hq(side), cost, null)], 0, ignoreArmor: true);
  }

  /// 没有可用目标时不消耗随机数。反制区和已知牌永远不参与抽取。
  void intel(Side side, int amount, int depth) {
    final owner = side.other;
    final p = s.player(owner);
    final positions = [
      for (var i = 0; i < p.hand.length; i++)
        if (!p.revealed.contains(i)) i,
    ];
    final n = min(amount, positions.length);
    if (n <= 0) return;
    final exposed = p.revealed.toSet();
    var rng = XorShift32(s.rng);
    for (var i = 0; i < n; i++) {
      budget.spend(depth);
      final (j, next) = rng.take(positions.length);
      rng = next;
      exposed.add(positions.removeAt(j));
    }
    s = s.copyWith(rng: rng.state);
    player(owner, p.copyWith(revealed: exposed));
    // 日志只公布实际数量。已知的卡名和位置只从当前视角读取。
    events.add(GameEvent(EventType.intel, side: side, value: n));
  }

  Piece expose(Piece unit) {
    if (!unit.has(Trait.covert)) return unit;
    final next = unit.copyWith(traits: unit.traits.difference({Trait.covert}));
    replace(next);
    events.add(
      GameEvent(
        EventType.unmask,
        side: unit.owner,
        source: unit.uid,
        cardId: unit.cardId,
        exposed: next,
      ),
    );
    return next;
  }

  void takeCommand(Piece u, Side side) {
    if (!rules[u.cardId].kind.isUnit || !canTakeCommand(s, side, u)) return;
    final solo = holdsFrontAlone(s, u);
    final slot = solo
        ? u.slot
        : s.pieces
              .where((p) => p.owner == side && p.lane == Lane.support)
              .length;
    // 原单位保留身份、受伤和状态。拆掉跨阵营的钳击，不重放部署或山地。
    unlinkPartners({u.uid});
    final unit = u.copyWith(
      owner: side,
      lane: solo ? Lane.front : Lane.support,
      slot: slot,
      links: const {},
      moved: false,
      attacks: 0,
      fresh: false,
    );
    s = s.copyWith(pieces: insertInLine(s.pieces, unit));
    events.add(
      GameEvent(
        EventType.control,
        side: side,
        source: u.uid,
        slot: slot,
        code: unit.lane.name,
      ),
    );
    if (solo) {
      events.add(GameEvent(EventType.capture, side: side, source: u.uid));
    }
  }
}
