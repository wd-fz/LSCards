import 'package:lscards/core/core.dart';

/// Examples live in tests only. Production checks the actual outcome and
/// accepts any winning sequence, including different slots or play order.
const solutions = <String, List<GameAction>>{
  'breakout': [Play(0, slot: 0), Advance(4, 2), Attack(4, 2)],
  'reach': [Attack(3, 2)],
  'breach': [Play(1, target: 4), Play(0, target: 3), Attack(3, 2)],
  'radar': [Attack(3, 2), Attack(4, 2)],
  'ambush': [Play(0, target: 4), Attack(4, 5), Advance(3, 1), Attack(3, 2)],
  'signal': [Play(0, slot: 0), Advance(6, 1), Attack(3, 2), Play(1, target: 4)],
  'wings': [
    Play(0, target: 4),
    Attack(3, 5),
    Attack(3, 6),
    Advance(4, 2),
    Attack(4, 2),
  ],
  'iron': [
    Play(2, target: 3),
    Play(1, target: 4),
    Play(0, target: 4),
    Advance(3, 1),
    Attack(3, 2),
  ],
};
