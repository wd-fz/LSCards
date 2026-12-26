import 'dart:io';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:test/test.dart';

void main() {
  late KPack pack;
  setUpAll(
    () => pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync()),
  );

  test('内置音效完整、离线可用且包含非静音 22.05 kHz 单声道 PCM', () {
    expect(
      pack.files.keys.where((k) => k.startsWith('assets/sfx/')),
      unorderedEquals(
        BattleSound.values.map((s) => 'assets/sfx/${s.file}.wav'),
      ),
    );
    for (final sound in BattleSound.values) {
      final bytes = pack.sound(sound.file)!;
      final data = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 16)), 'WAVEfmt ');
      expect(data.getUint16(20, Endian.little), 1);
      expect(data.getUint16(22, Endian.little), 1);
      expect(data.getUint32(24, Endian.little), 22050);
      expect(data.getUint16(34, Endian.little), 16);
      expect(data.getUint32(40, Endian.little), bytes.length - 44);
      var peak = 0;
      for (var i = 44; i < bytes.length; i += 2) {
        final v = data.getInt16(i, Endian.little).abs();
        if (v > peak) peak = v;
      }
      expect(peak, inInclusiveRange(1000, 32766), reason: sound.file);
    }
  });
  test('隐蔽来源只用通用音效，反击与实际兵种匹配，声像跟随所在战线', () {
    const attack = GameEvent(EventType.retaliate, source: 7, target: 1);
    final hidden = Piece.hidden(7, Side.b, 0);
    final hq = Piece.deploy(1, Side.a, pack.rules['tide.hq'], 0);
    final wing = Piece.deploy(8, Side.b, pack.rules['ridge.puma'], 1);
    BattleCue cue(Piece actor) =>
        BattleCue.visible(attack, [actor, hq, wing], pack.rules, Side.a);
    final masked = cue(hidden);
    expect(masked.kind, isNull);
    expect(masked.sound, BattleSound.attack);
    final open = cue(Piece.deploy(7, Side.b, pack.rules['ridge.howitzer'], 0));
    expect(open.sound, BattleSound.howitzer);
    expect(open.pan, isNegative);
    expect(open.pan, masked.pan);
    expect(
      open.gain,
      lessThan(const BattleCue(GameEvent(EventType.attack)).gain),
    );
    expect(open.sound!.fallback, BattleSound.attack);
    expect(
      const BattleCue(GameEvent(EventType.secretSet, cardId: 'ridge.howitzer'))
          .sound,
      BattleSound.lock,
    );
  });

  test('区分总部受击、抵挡和观察者胜负', () {
    final hq = Piece.deploy(1, Side.a, pack.rules['tide.hq'], 0);
    BattleSound? resolve(GameEvent e, Side viewer) =>
        BattleCue.visible(e, [hq], pack.rules, viewer).sound;
    expect(
      resolve(const GameEvent(EventType.damage, target: 1, value: 3), Side.a),
      BattleSound.breach,
    );
    expect(
      resolve(const GameEvent(EventType.damage, target: 1, value: 0), Side.a),
      BattleSound.ricochet,
    );
    const victory = GameEvent(EventType.victory, side: Side.a);
    expect(resolve(victory, Side.a), BattleSound.victory);
    expect(resolve(victory, Side.b), BattleSound.defeat);
    expect(resolve(const GameEvent(EventType.error), Side.a), isNull);
  });
}
