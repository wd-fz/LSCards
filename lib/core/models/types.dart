enum Side {
  a,
  b;

  Side get other => this == a ? b : a;
}

enum Lane { support, front }

enum Phase { mulligan, battle, finished }

enum CardKind {
  headquarters,
  infantry,
  tank,
  artillery,
  fighter,
  bomber,
  order,
  counter;

  bool get isUnit => switch (this) {
    headquarters || order || counter => false,
    _ => true,
  };
  bool get isAir => this == fighter || this == bomber;
  bool get isGround => this == infantry || this == tank;
}

enum Trait {
  blitz,
  guard,
  ambush,
  smoke,
  armor,
  doubleStrike,
  mobilize,
  mountain,
  shock,
  covert,
  cooperation,
  salvage,
  captured,
  veteran,
  resistance;

  bool get stacked => this == armor || this == resistance;
  bool get runtimeOnly => this == captured || this == veteran;
}

enum Rarity {
  standard(4),
  limited(3),
  special(2),
  elite(1);

  const Rarity(this.copies);
  final int copies;
}

enum Allegiance { ally, enemy, any }
