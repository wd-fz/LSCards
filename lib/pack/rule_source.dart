import 'dart:convert';

import '../core/core.dart';
import 'kpack.dart';

/// Human-editable JSON. Only the *rules* are transferred. Identity, faction,
/// artwork, ownership and the pack's trusted rule version are never accepted.
abstract final class RuleSource {
  static const maxBytes = 128 * 1024;

  static Json _flatten(Ability a) {
    final json = a.toJson();
    final data = json.remove('program') ?? json.remove('advanced');
    return {
      if (data != null) ...asJson(data) else 'trigger': json.remove('trigger'),
      ...json,
    };
  }

  static String encode(Iterable<Ability> abilities) {
    final rows = abilities.map(_flatten).toList();
    for (final row in rows) {
      for (final e in asJsonList(row['effects'])) {
        final selector = asJson(e['selector']);
        if (selector['side'] == 'any') selector.remove('side');
        if (selector['includeHq'] == false) selector.remove('includeHq');
        if (selector.length == 1 && selector['target'] == 'self') {
          e.remove('selector');
        }
        final type = EffectType.values.byName(e['type'] as String);
        if (e['defense'] == 0 && type != EffectType.buff) e.remove('defense');
        if (e['amount'] == 1 && !type.hasFormula) e.remove('amount');
      }
      if (row['branch'] == 'sequence') row.remove('branch');
    }
    return const JsonEncoder.withIndent('  ').convert(rows);
  }

  static Iterable<Json> asJsonList(Object? rows) => (rows as List).map(asJson);

  static List<Ability> parse(String text, {RuleLocations? locations}) {
    final index = locations ?? RuleLocations();
    index._offsets.clear();
    if (text.length > maxBytes) throw const FormatException('source.size');
    final bytes = utf8.encode(text);
    if (bytes.length > maxBytes) throw const FormatException('source.size');
    final raw = readJson(bytes, limit: maxBytes);
    if (raw is! List || raw.length > 16) {
      throw const FormatException('source.list');
    }
    index._index(text);
    final next = <Ability>[];
    for (final (i, item) in raw.indexed) {
      final offset = index._offsets['/$i'];
      if (item is! Json ||
          item['effects'] is! List ||
          (item['effects'] as List).length > 32) {
        throw FormatException('source.list', null, offset);
      }
      try {
        final fields = {...item};
        final effects = asJsonList(fields.remove('effects'))
            .map(
              (e) => <String, Object?>{
                'selector': const Selector(Target.self).toJson(),
                ...e,
              },
            )
            .toList();
        final condition = fields.remove('condition');
        final ability = Ability.fromJson({
          'program': fields,
          'condition': ?condition,
          'effects': effects,
        });
        // The binary pack parser is intentionally lenient for legacy fields.
        // In the editor catch misspellings instead of silently losing work.
        _verify(item, _flatten(ability), index, '/$i');
        next.add(ability);
      } on TypeError {
        throw FormatException('source.ability', next.length + 1, offset);
      } on ArgumentError {
        throw FormatException('source.ability', next.length + 1, offset);
      }
    }
    return List.unmodifiable(next);
  }

  static void _verify(
    Object? supplied,
    Object? saved,
    RuleLocations positions,
    String path, [
    String parent = 'rule',
  ]) {
    if (supplied is Json && saved is Json) {
      for (final e in supplied.entries) {
        if (!saved.containsKey(e.key)) {
          // Only tolerate a redundant default in its original node. A
          // misplaced option such as a formula's divisor on a selector is a
          // typo, even if its numeric value happens to be the default.
          final defaults = switch (parent) {
            'rule' => const {
              'branch',
              'skill',
              'limit',
              'uses',
              'stackLimit',
              'lifetime',
            },
            'effects' => const {
              'origin',
              'zone',
              'scope',
              'farewell',
              'destination',
              'key',
            },
            'condition' || 'children' => const {'key'},
            'selector' || 'bearer' => const {
              'radius',
              'skip',
              'take',
              'shuffled',
              'allowEmpty',
              'union',
            },
            'repeat' ||
            'amountFrom' ||
            'defenseFrom' ||
            'measure' ||
            'takeFrom' => const {
              'factor',
              'divisor',
              'cap',
              'offset',
              'key',
              'side',
            },
            'adjust' => const {'absolute'},
            'match' || 'where' => const {'sameName', 'other', 'external'},
            _ => const <String>{},
          };
          if (defaults.contains(e.key) && _optional[e.key] == e.value) continue;
          if (parent == 'effects' &&
              (e.key == 'traits' || e.key == 'extra') &&
              e.value is List &&
              (e.value as List).isEmpty) {
            continue;
          }
          throw FormatException(
            'source.key',
            e.key,
            positions._offsets['$path/${e.key}'],
          );
        }
        _verify(e.value, saved[e.key], positions, '$path/${e.key}', e.key);
      }
    } else if (supplied is List && saved is List) {
      if (supplied.length != saved.length) {
        throw const FormatException('source.list');
      }
      for (final (i, v) in supplied.indexed) {
        _verify(v, saved[i], positions, '$path/$i', parent);
      }
    } else if (supplied != saved) {
      throw const FormatException('source.invalid');
    }
  }

  static const _optional = {
    'branch': 'sequence',
    'limit': 'none',
    'uses': 1,
    'stackLimit': 24,
    'lifetime': 'instant',
    'origin': 'specified',
    'destination': 'support',
    'zone': 'hand',
    'farewell': 'none',
    'skill': '',
    'key': '',
    'factor': 1,
    'divisor': 1,
    'offset': 0,
    'cap': 999,
    'radius': 0,
    'skip': 0,
    'take': 0,
    'allowEmpty': false,
    'union': false,
    'shuffled': false,
    'external': false,
    'sameName': false,
    'other': false,
    'absolute': false,
    'scope': 'unit',
    'side': 'ally',
  };

  static List<Diagnostic> check(
    RuleBook pack,
    CardDef current,
    List<Ability> rules,
  ) {
    final card = current.copyWith(abilities: rules);
    final draft = RuleBook(
      factions: pack.factions.values,
      keywords: pack.definitions.values,
      cards: {...pack.cards, card.id: card}.values,
    );
    return const CardLinter().inspect(card, draft);
  }
}

/// UTF-16 offsets match TextEditingController selections on every platform.
/// Run only after the bounded JSON decoder has accepted the input. We need
/// original positions and duplicate names, both discarded by jsonDecode.
final class RuleLocations {
  final _offsets = <String, int>{};

  int? locate(String diagnosticPath) {
    final parts = diagnosticPath.split('.');
    final rule = int.tryParse(parts.first);
    if (rule == null || rule < 1) return null;
    if (parts.length == 2) {
      final effect = int.tryParse(parts.last);
      if (effect != null && effect > 0) {
        return _offsets['/${rule - 1}/effects/${effect - 1}'];
      }
    }
    return _offsets['/${rule - 1}'];
  }

  // Preserve escaped quotes, including those inside a skill name. Punctuation
  // between values has already been checked by the standard JSON decoder.
  static final _tokens = RegExp(r'"(?:[^"\\]|\\.)*"|[{}\[\]]|[^\s,:"{}\[\]]+');

  void _index(String text) {
    _offsets.clear();
    final tokens = _tokens.allMatches(text).iterator;
    void visit(String path, int depth) {
      if (depth > 48) throw const FormatException('source.invalid');
      final item = tokens.current;
      _offsets.putIfAbsent(path, () => item.start);
      if (item[0] == '[') {
        var i = 0;
        while (tokens.moveNext() && tokens.current[0] != ']') {
          visit('$path/${i++}', depth + 1);
        }
      } else if (item[0] == '{') {
        final keys = <String>{};
        while (tokens.moveNext() && tokens.current[0] != '}') {
          final name = tokens.current;
          final token = name[0]!;
          final key = token.contains('\\')
              ? jsonDecode(token) as String
              : token.substring(1, token.length - 1);
          if (!keys.add(key)) {
            throw FormatException('source.duplicate', key, name.start);
          }
          final child = '$path/$key';
          _offsets[child] = name.start;
          if (tokens.moveNext()) visit(child, depth + 1);
        }
      }
    }

    if (tokens.moveNext()) visit('', 0);
  }
}
