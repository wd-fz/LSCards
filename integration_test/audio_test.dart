import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/ui/battle/audio.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'overlapping tables keep playing after the previous route is disposed',
    (t) async {
      final bytes = await rootBundle.load('assets/harbor.kpack');
      final pack = KPack.decode(Uint8List.sublistView(bytes));
      final first = TableAudio(pack), second = TableAudio(pack);
      final engine = SoLoud.instance;
      addTearDown(() async {
        await first.close();
        await second.close();
        if (engine.isInitialized) engine.deinit();
      });
      final count = pack.files.keys
          .where((p) => p.startsWith('assets/sfx/'))
          .length;
      expect(count, isPositive);
      await first.enable(true);
      expect(
        engine.activeSounds.length,
        count,
        reason: 'Use an audio device or a virtual output for this integration test.',
      );
      await second.enable(true);
      expect(engine.activeSounds.length, count * 2);
      await first.close();
      expect(
        engine.activeSounds.length,
        count,
        reason: 'The next route must retain its own sounds.',
      );
      await second.enable(false);
      second.cue(const GameEvent(EventType.attack));
      expect(engine.activeSounds.any((s) => s.handles.isNotEmpty), isFalse);
      await second.enable(true);
      second.cue(const GameEvent(EventType.attack));
      expect(engine.activeSounds.any((s) => s.handles.isNotEmpty), isTrue);
      await second.close();
      expect(engine.activeSounds, isEmpty);

      // Simulate a fast restart while the preceding table is still loading.
      final third = TableAudio(pack), fourth = TableAudio(pack);
      await Future.wait([
        third.enable(true),
        fourth.enable(true),
        third.close(),
      ]);
      expect(engine.activeSounds.length, count);
      fourth.cue(const GameEvent(EventType.advance));
      expect(engine.activeSounds.any((s) => s.handles.isNotEmpty), isTrue);
      await fourth.close();
      expect(engine.activeSounds, isEmpty);
    },
  );
}
