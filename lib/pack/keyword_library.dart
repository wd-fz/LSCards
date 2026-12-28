import '../core/core.dart';

/// All entry points (editor, validation, copying and import) follow the same
/// literal references, including those in functions and query handlers.
extension KeywordLibrary on RuleBook {
  static const maxDefinitions = 128;
  static const maxBindings = 16;

  RuleBook editing({
    CardDef? card,
    Iterable<ScriptKeyword>? library,
    Map<String, CardDef> changes = const {},
  }) => RuleBook(
    cards: card == null && changes.isEmpty
        ? cards.values
        : {...cards, ...changes, ?card?.id: card!}.values,
    factions: factions.values,
    keywords: library ?? definitions.values,
  );

  // Some early workshop packs wrote an actual stack declaration into the
  // first line of manually authored text. Update that token only, never a
  // quantity in an effect like “获得抵抗1” or “触发一次抵抗”.
  static final _printedLevel = RegExp(
    r'(^|[，、,·]\s*)抵抗(?: *\d+)?(?=\s*([，、,·。；;\n]|$))',
  );

  static String rebindText(CardDef? old, CardDef card, String text) {
    if (old == null ||
        old.resistance == 0 ||
        old.resistance == card.resistance) {
      return text;
    }
    final m = _printedLevel.firstMatch(text);
    if (m == null) return text;
    if (card.resistance > 0) {
      return text.replaceRange(m.start, m.end, '${m[1]}抵抗${card.resistance}');
    }
    if (m.start == 0) {
      return text
          .substring(m.end)
          .replaceFirst(RegExp(r'^\s*[，、,·。；;]\s*'), '')
          .trimLeft();
    }
    return text
        .replaceRange(m.start, m.end, '')
        .replaceFirstMapped(RegExp(r'\s+([，、。；;])'), (m) => m[1]!)
        .trimRight();
  }

  /// Keyword labels are resolved when drawing the card. Authored effect
  /// text never has to be regenerated just because a shared label changed.
  String printed(CardDef c, String body) {
    final labels = <String>[];
    final resistance = definitions[ScriptKeyword.resistanceId];
    if (resistance != null && c.usesResistance) {
      final printed = _printedLevel.firstMatch(body);
      if (printed != null && c.resistance > 0) {
        body = body.replaceRange(
          printed.start,
          printed.end,
          '${printed[1]}抵抗${resistance.numbered ? ' ${c.resistance}' : ''}',
        );
      }
      body = body.replaceAll('抵抗', resistance.name);
      if (printed == null &&
          c.resistance > 0 &&
          !body
              .split('\n')
              .first
              .split(' · ')
              .contains(resistance.label(c.resistance))) {
        labels.add(resistance.label(c.resistance));
      }
    }
    for (final id in c.keywords.keys.toList()..sort()) {
      final title = keywords[id]?.label(c.keywords[id]!) ?? id;
      if (!body.split('\n').first.split(' · ').contains(title)) {
        labels.add(title);
      }
    }
    if (labels.isEmpty) return body;
    return [labels.join(' · '), if (body.isNotEmpty) body].join('\n');
  }

  /// An id is a link, not a piece of prose. Changing a label never rewrites
  /// a source file. Cycles such as two passive tags testing each other are OK.
  Set<String> referencedBy(CardDef card) => {
    ...card.keywordLevels.keys,
    ...card.program.keywords,
    if (card.usesResistance) ScriptKeyword.resistanceId,
  };

  Set<String> closure(CardDef card) {
    final found = <String>{};
    final todo = referencedBy(card).toList();
    while (todo.isNotEmpty) {
      final id = todo.removeLast();
      final k = keywords[id];
      if (k == null || !found.add(id)) continue;
      todo.addAll(k.program.keywords);
    }
    return found;
  }

  /// Cyclic/self references must not make the definition itself undeletable.
  ({List<CardDef> cards, List<ScriptKeyword> keywords}) usesOf(String id) => (
    cards: [
      for (final c in cards.values)
        if (referencedBy(c).contains(id)) c,
    ],
    keywords: [
      for (final k in keywords.values)
        if (k.id != id && k.program.keywords.contains(id)) k,
    ],
  );

  List<CardDef> affectedBy(String id) => [
    for (final c in cards.values)
      if (closure(c).contains(id)) c,
  ];

  ScriptProblem? checkScript(CardScript code, {CardKind? kind}) =>
      code.validate(
        keyword: kind == null,
        knownKeyword: knownKeyword,
        cardKind: (id) => cards[id]?.kind,
        kind: kind,
      );

  /// Built-in battle traits already have a meaning in printed card text and
  /// script calls. Reserve both their keys and labels to avoid ambiguity.
  static final _reserved = <String>{
    for (final t in Trait.values)
      if (t != Trait.resistance) t.name.toLowerCase(),
    '闪击',
    '守护',
    '伏击',
    '烟幕',
    '重甲',
    '奋战',
    '山地',
    '动员',
    '冲击',
    '隐蔽',
    '协力',
    '流亡',
    '收缴',
    '被收缴',
    '老兵',
  };

  String? checkDefinition(ScriptKeyword def) {
    final id = def.id;
    final name = def.name;
    final legacy = id == ScriptKeyword.resistanceId;
    if (!ScriptKeyword.identifier.hasMatch(id)) {
      return '编号需为 1 到 32 个汉字、字母、数字或下划线，不能以数字开头。';
    }
    if (!ScriptKeyword.validName(name)) return '显示名称需为 1 到 20 个字符。';
    if (def.description.length > 512 ||
        RegExp(r'[\x00-\x09\x0b-\x1f\x7f\u202a-\u202e\u2066-\u2069]')
            .hasMatch(def.description)) {
      return '说明限 512 个字符，不能包含控制字符。';
    }
    if (def.maxStacks < 1 || def.maxStacks > 99) return '层数上限为 1 到 99。';
    final parts = {name.toLowerCase(), id.toLowerCase()};
    if (parts.any(_reserved.contains) ||
        !legacy && (parts.contains('抵抗') || parts.contains('resistance'))) {
      return '显示名称或编号与已有战斗词条冲突。';
    }
    for (final k in keywords.values) {
      if (k.id != id &&
          (parts.contains(k.id.toLowerCase()) ||
              parts.contains(k.name.toLowerCase()))) {
        return '名称或编号已用于「${k.name}」。';
      }
    }
    return null;
  }

  /// Used for the per-card clipboard format. Never overwrite a recipient's
  /// logic or silently install unreferenced definitions from an attachment.
  List<ScriptKeyword> mergeShared(
    CardDef model,
    Iterable<ScriptKeyword> incoming,
  ) {
    final added = {...definitions};
    final received = <String>{};
    for (final k in incoming) {
      final old = keywords[k.id];
      if (!received.add(k.id) ||
          old != null &&
              canonicalJson(old.toJson()) != canonicalJson(k.toJson())) {
        throw FormatException('词条编号 ${k.id} 已有不同定义。');
      }
      if (old == null) added[k.id] = k;
    }
    if (added.length > maxDefinitions) throw const FormatException('词条数量超限。');
    final book = editing(card: model, library: added.values);
    final required = book.closure(model);
    if (!required.containsAll(received)) {
      throw const FormatException('分享码含未被引用的词条。');
    }
    for (final id in received) {
      final def = book.keywords[id]!;
      final issue = book.checkDefinition(def) ?? def.program.problem?.message;
      if (issue != null) throw FormatException(issue);
    }
    return List.unmodifiable(added.values);
  }
}
