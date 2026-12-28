fn 点亮(增量: int) {
  add(me, "信号", 增量);
  let 总量 = get(me, "信号");
  trace(总量);
  if 总量 >= 6 {
    add(me, "信号", -6);
    damage(enemyHQ, 20);
  }
}

on signal("发报") {
  点亮(value);
}

on turnStart when allies.length >= 3 {
  点亮(1);
}
