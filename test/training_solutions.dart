import 'package:lscards/core/core.dart';

/// Examples live in tests only. Production checks the actual outcome and
/// accepts any winning sequence, including different slots or play order.
const solutions = <String, List<GameAction>>{
  'breakout': [Play(0, slot: 0), Advance(4, 0), Attack(4, 2)],
  'reach': [Attack(3, 2)],
  'breach': [Play(1, target: 4), Play(0, target: 3), Attack(3, 2)],
  'radar': [Attack(3, 2), Attack(4, 2)],
  'ambush': [Play(0, target: 4), Attack(4, 5), Advance(3, 0), Attack(3, 2)],
  'signal': [Play(0, slot: 0), Advance(6, 0), Attack(3, 2), Play(1, target: 4)],
  'wings': [Play(0, target: 3), Attack(3, 7), Attack(3, 2)],
  'iron': [
    Play(2, target: 3),
    Play(1, target: 4),
    Play(0, target: 4),
    Advance(3, 0),
    Attack(3, 2),
  ],
  'form': [Play(0, slot: 1), Attack(3, 2), Attack(4, 2)],
  'cover': [Attack(3, 5), Attack(4, 2)],
  'smoke': [Play(0, target: 4), Attack(3, 2)],
  'chain': [
    Play(1, slot: 0),
    Play(0, slot: 2),
    Play(0, target: 6),
    Attack(6, 2),
  ],
  'crossing': [Attack(3, 4), Advance(3, 0), Attack(3, 2)],
  'supply': [Play(0, slot: 1), Play(0), Attack(3, 2), Attack(5, 2)],
  'aid': [Play(0, target: 3), Play(0, target: 3), Attack(3, 4), Attack(3, 2)],
  'fallback': [
    Play(0, target: 4),
    Play(0, target: 4),
    Advance(3, 0),
    Attack(3, 2),
  ],
  'pin': [Attack(4, 2), Attack(3, 2), Attack(3, 2)],
  'reinforce': [
    Play(0),
    Play(0, slot: 0),
    Play(0, target: 7),
    Attack(7, 2),
    Attack(4, 2),
  ],
  'pair': [Play(0, slot: 1, target: 3), Attack(3, 2), Attack(3, 2)],
  'protect': [Play(0, target: 3), Attack(3, 2)],
  'listening': [Play(0, slot: 0), Play(0)],
  'turncoat': [Play(0, target: 3), Attack(3, 2)],
  'unveil': [Attack(3, 5), Play(0, target: 5), Advance(4, 0), Attack(4, 2)],
  'rally': [Play(0, slot: 0), Advance(4, 0), Attack(4, 2)],
  'wounded': [
    Play(0, target: 4),
    Play(0, target: 4),
    Advance(3, 0),
    Attack(3, 2),
  ],
};
