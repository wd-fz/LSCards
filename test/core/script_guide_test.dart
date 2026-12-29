import 'dart:io';
import 'dart:math';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/script_help.dart';
import 'package:test/test.dart';

import 'fixture.dart';
import '../../tool/test_archives.dart' show testArchive;

void main() {
  const a = Side.a, b = Side.b;
  final guide = File('docs/SCRIPTING.md').readAsStringSync();
  final sources = RegExp(r'```lscards\n([\s\S]*?)\n```')
      .allMatches(guide)
      .map((m) => m[1]!)
      .toList();
  String sample(String contains) =>
      sources.singleWhere((c) => c.contains(contains));
  CardDef order(String code, [String id = 'test']) =>
      spell(id, const []).copyWith(abilities: const [], script: code);

  test('教程和附件中的抵抗、信号群岛与玩家实际使用的源码一致', () {
    expect(sample('return -level'), ScriptKeyword.resistance.source.trim());
    final relay = KPack.decode(
      testArchive('docs/examples/relay.kpack').readAsBytesSync(),
    );
    expect(relay.rules['relay.hq'].script, sample('fn 点亮'));
    expect(
      File('docs/examples/relay.ls').readAsStringSync().trim(),
      sample('fn 点亮'),
    );
    final readme = File('README.md').readAsStringSync();
    for (final m in RegExp(r'```lscards\n([\s\S]*?)\n```').allMatches(readme)) {
      expect(CardScript.compile(m[1]!).problem, isNull);
    }
  });

  test('岸防电台区分 2 与 3 攻击，次回合清空计数', () {
    final radio = card(
      'radio',
      CardKind.infantry,
    ).copyWith(script: sample('fn 频率'));
    final g = engine([radio]);
    final before = arena(
      hand: [radio.id],
      pieces: [
        unit(3, b, 'foot', 0).copyWith(attack: 2),
        unit(4, b, 'foot', 1),
      ],
    );
    final fired = act(before, const Play(0, slot: 0), game: g).state;
    expect(fired.piece(3)!.health, 4);
    expect(fired.piece(4)!.health, 3);
    expect(fired.a.marks('信道'), 4);
    final enemy = act(fired, const EndTurn(), game: g).state;
    final drawn = act(enemy, const EndTurn(), game: g).state;
    expect(drawn.a.marks('信道'), 0);
    expect(drawn.a.hand, ['foot', 'gun']);
  });

  test('折光减伤、消耗层数、耗尽抽牌、另一张指令定向恢复层数', () {
    final def = ScriptKeyword(
      id: 'prism',
      name: '折光',
      maxStacks: 4,
      source: sample('on stacksChanged'),
    );
    final bearer = card(
      'prism.unit',
      CardKind.infantry,
      power: 3,
      hp: 8,
    ).withKeyword(def.id, 2);
    final restore = order(sample('target ally'));
    final hit = order('on deploy { damage(allies[0], 3); }', 'hit');
    final glance = order('on deploy { damage(allies[0], 1); }', 'glance');
    final g = GameEngine(
      RuleBook(
        cards: [...baseCards, bearer, restore, hit, glance],
        factions: [const Faction('n', 'hq')],
        keywords: [def],
      ),
    );
    final s = arena(
      hand: ['glance', 'hit', 'hit', 'test'],
      pieces: [
        unit(3, a, bearer.id, 0, game: g),
        unit(4, a, 'foot', 1),
      ],
    );
    final untouched = act(s, const Play(0), game: g).state;
    expect(untouched.piece(3)!.health, 8);
    expect(untouched.piece(3)!.stacks('prism'), 2);
    final once = act(untouched, const Play(0), game: g).state;
    expect(once.piece(3)!.health, 7);
    expect(once.piece(3)!.stacks('prism'), 1);
    final none = act(once, const Play(0), game: g).state;
    expect(none.piece(3)!.health, 5);
    expect(none.piece(3)!.stacks('prism'), 0);
    expect(none.a.hand, ['test', 'foot']);
    expect(g.apply(none, a, const Play(0, target: 4)).accepted, isFalse);
    final finalState = act(none, const Play(0, target: 3), game: g).state;
    expect(finalState.piece(3)!.stacks('prism'), 2);
  });

  test('教程中的反制只取消指令，评分循环找到最高分敌军', () {
    final counter = card(
      'guide.stop',
      CardKind.counter,
    ).copyWith(script: sample('on enemyPlay'));
    final g = engine([counter, order(sample('fn 评分'))]);
    final before = arena(
      hand: ['test'],
      pieces: [
        unit(3, b, 'foot', 0),
        unit(4, b, 'foot', 1).copyWith(attack: 7),
      ],
    );
    final after = act(before, const Play(0), game: g).state;
    expect(after.piece(3)!.health, 4);
    expect(after.piece(4)!.health, 1);
    final armed = arena(
      hand: ['test'],
      secrets: ['guide.stop'],
      pieces: before.pieces.skip(2).toList(),
    );
    final blocked = act(armed, const Play(0), game: g).state;
    expect(blocked.piece(4)!.health, 4);
    expect(blocked.b.secrets, isEmpty);
  });

  test('补全识别函数、参数和当前块，不把注释、已出块局部量或指令当成单位', () {
    final refs = ScriptHelp.entries(
      RuleBook(
        cards: baseCards,
        factions: const [],
        keywords: [ScriptKeyword(id: 'tune', name: '调频')],
      ),
      kind: CardKind.infantry,
      name: (n) => n,
      translate: (k) => k,
    ).toList();
    List<String> complete(String prefix) => ScriptHelp.complete(
      prefix,
      prefix.length,
      refs,
    ).hints.map((h) => h.symbol).toList();
    const fn = 'fn 次数(队友: unit): int { return 队友.attack; }';
    expect(complete('$fn on deploy { let n = 次'), ['次数']);
    expect(complete('fn 次数(队友: unit): int { return 队友.'), contains('.attack'));
    expect(complete('for u in allies { if u.'), isNot(contains('.credits')));
    expect(complete('on deploy { grant(self, "调'), ['tune']);
    expect(complete('on deploy { convert(self, "'), contains('foot'));
    expect(complete('on deploy { convert(self, "'), isNot(contains('strike')));
    expect(complete('on deploy { add(me,"风速",1); add(me,"风'), ['风速']);
    expect(complete('on signal("通信") { emit("通'), ['通信']);
    expect(complete('on deploy { if true { let 次数=1; } 次'), isEmpty);
    expect(complete('on deploy { let 次数=1; 次'), ['次数']);
    expect(complete('// fn 次数() {}\non deploy { 次'), isEmpty);
    expect(complete('on deploy { trace("let 次数"); 次'), isEmpty);
  });

  test('任意输入中间态和损坏的脚本始终返回可定位诊断', () {
    final r = Random(116);
    const fragments = [
      '{',
      '}',
      '[',
      ']',
      '(',
      ')',
      ';',
      'let',
      'target',
      'when',
      '-',
      ' ',
      '\n',
      '\t',
      'fn',
      '"',
      '"}}"',
      'true',
      '+',
      '/',
      '!=',
      '//',
      'on',
      '1',
      '-1',
      '变量',
      'if',
      'else',
      '\\',
      '0',
      'repeat',
      '()',
      'while',
      'self',
      'trace',
      '🥁',
      '!',
      '\u0000',
    ];
    void parse(String text) {
      ScriptSymbols.before(text);
      final script = CardScript.compile(text);
      if (script.problem case final e?) {
        expect(e.offset, inInclusiveRange(0, text.length));
        expect(e.position(text).line, isPositive);
      }
    }

    for (final s in sources) {
      for (var i = 0; i <= s.length; i++) {
        parse(s.substring(0, i));
      }
      for (var i = 0; i < 180; i++) {
        final at = r.nextInt(s.length);
        parse(
          s.replaceRange(
            at,
            min(s.length, at + r.nextInt(4)),
            fragments[r.nextInt(fragments.length)],
          ),
        );
      }
    }
    parse('on deploy { ${'if true {} else ' * 1500}{} }');
    parse('on deploy { trace(${'(' * 4000}1); }');
  });
}
