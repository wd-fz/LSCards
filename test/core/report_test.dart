import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:test/test.dart';

import '../../tool/simulate.dart' show duel;

void main() {
  late KPack base;
  late MatchLog log;
  setUpAll(() async {
    base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
    log = await duel(base, 1);
  });
  test('all public report points agree with both seats, including combat and neutralization', () {
    final replay = ReplayTimeline.verify(base, log);
    final report = replay.report;
    final events = <GameEvent>[];
    expect(report.points, hasLength(replay.length));
    expect(report.points.first.a.defense, 20);
    expect(report.points.first.b.defense, 20);
    expect(
      report.peak,
      report.points
          .expand((p) => [p.a.defense, p.b.defense])
          .reduce((a, b) => a > b ? a : b),
    );
    expect(() => report.points.clear(), throwsUnsupportedError);
    for (final (i, p) in report.points.indexed) {
      final view = replay.view(i, Side.a);
      events.addAll(replay.events(i));
      expect(p.turn, view.turn);
      expect(p.front, view.front);
      for (final side in Side.values) {
        final hq = view.pieces.firstWhere(
          (piece) =>
              piece.owner == side &&
              base.rules[piece.cardId].kind == CardKind.headquarters,
        );
        final score = side == Side.a ? p.a : p.b;
        int count(EventType type) =>
            events.where((e) => e.side == side && e.type == type).length;
        expect(score.defense, hq.health);
        expect(score.deployed, count(EventType.deploy));
        expect(score.lost, count(EventType.death));
        expect(score.captured, count(EventType.capture));
        expect(score.orders, count(EventType.order));
        expect(score.revealed, count(EventType.reveal));
      }
    }
    final end = report.points.last;
    expect(replay.winner == Side.a ? end.b.defense : end.a.defense, 0);
    expect(replay.winner == Side.a ? end.a.defense : end.b.defense, isPositive);
  });
  test(
    'previous and next jump to actual changes and turn start is inclusive',
    () {
      final r = ReplayTimeline.verify(base, log).report;
      final changes = <int>[];
      for (var i = 1; i < r.points.length; i++) {
        final now = r.points[i], old = r.points[i - 1];
        if ((now.a.defense, now.b.defense, now.front) !=
            (old.a.defense, old.b.defense, old.front)) {
          changes.add(i);
        }
      }
      expect(changes.length, greaterThan(8));
      for (var i = 0; i < r.points.length; i++) {
        expect(
          r.changeFrom(i, forward: true),
          changes.where((x) => x > i).firstOrNull,
        );
        expect(
          r.changeFrom(i, forward: false),
          changes.where((x) => x < i).lastOrNull,
        );
        expect(
          r.turnStart(i),
          r.points.indexWhere((p) => p.turn == r.points[i].turn),
        );
      }
    },
  );
  test('only finished official matches expose review, including a resignation in the opening', () async {
    final game = PlaySession.start(base, log.setup);
    addTearDown(game.close);
    expect(game.review, throwsStateError);
    await game.submit(const Resign());
    final replay = game.review();
    final report = replay.report;
    expect(report.changeFrom(0, forward: true), isNull);
    expect(report.turnStart(1), 0);
    expect(report.points, hasLength(2));
    final training = PlaySession.rehearse(base, replay, 0);
    addTearDown(training.close);
    await training.submit(const Resign());
    expect(training.review, throwsStateError);
  });
}
