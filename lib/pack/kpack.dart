import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../core/core.dart';
import 'appearance.dart';
import 'image_limits.dart';
import 'linter.dart';
import 'keyword_library.dart';

export 'appearance.dart';
export 'linter.dart';
export 'keyword_library.dart';

part 'previous.dart';
part 'rarity_upgrade.dart';
part 'mod.dart';
part 'composition.dart';
part 'workshop_ids.dart';

const _cards = 'rules/cards.json';
const _keywords = 'rules/keywords.json';
const _factions = 'rules/factions.json';
const _appearance = 'assets/appearance.json';
const _manifest = 'manifest.json';
const int _mb = 1024 * 1024;

Uint8List jsonBytes(Object? value) => utf8.encode(canonicalJson(value));

Object? readJson(Uint8List bytes, {int limit = 2 * _mb}) {
  if (bytes.length > limit) throw const FormatException('JSON size limit');
  final root = jsonDecode(utf8.decode(bytes)) as Object?;
  // Validate nesting before instantiating recursive condition nodes.
  void visit(Object? node, int depth) {
    if (depth > 48) throw const FormatException('JSON nesting');
    if (node is Json) {
      for (final value in node.values) {
        visit(value, depth + 1);
      }
    } else if (node is List<Object?>) {
      for (final value in node) {
        visit(value, depth + 1);
      }
    }
  }

  visit(root, 0);
  return root;
}

/// The ZIP is a transport. Only path + canonical rules JSON affect gameplay.
/// The bytes are retained for lossless round trips, including custom locales.
final class KPack {
  KPack._(this.id, this.files, [this._standalone, this._combined = false]);

  // Only a union rebuilt from individually validated archives can have a
  // larger generated JSON table. Keep every imported table bounded at 2 MiB.
  final bool _combined;
  static const styleLimit = CardLinter.cardLimit + 256;
  static const combinedStyleLimit = CardLinter.combinedCardLimit + 1024;
  static const combinedByteLimit = 192 * _mb;
  Object? _table(Uint8List bytes) =>
      readJson(bytes, limit: (_combined ? 8 : 2) * _mb);

  // Pre-overlay saves used the unmodified workshop archive's rules.
  final KPack? _standalone;

  final String id;
  final Map<String, Uint8List> files;
  late final KPack? beforeJapan = _beforeExpansion(
    this,
    'assets/japan.json',
    _priorJapan,
  );
  late final KPack? beforeManuscript = _beforeExpansion(
    beforeJapan ?? this,
    'assets/manuscript.json',
    _priorManuscript,
  );
  late final KPack? beforeInterdiction = _beforeExpansion(
    beforeManuscript ?? this,
    'assets/interdiction.json',
    _priorInterdiction,
  );
  late final KPack? beforeSupply = _beforeExpansion(
    beforeInterdiction ?? this,
    'assets/supply.json',
    _priorSupply,
  );
  late final KPack? beforeRally = _beforeExpansion(
    beforeSupply ?? this,
    'assets/rally.json',
    _priorRally,
  );
  late final KPack? beforeSupport = _beforeExpansion(
    beforeRally ?? this,
    'assets/support.json',
    _priorSupport,
  );
  late final KPack? beforeReinforcements = _beforeExpansion(
    beforeSupport ?? this,
    'assets/reinforcements.json',
    _priorReinforcements,
  );
  late final KPack? beforeConvert = _beforeExpansion(
    beforeReinforcements ?? this,
    'assets/conversion.json',
    _priorConvert,
  );
  late final KPack? beforeCounters = _beforeExpansion(
    beforeConvert ?? this,
    _counterArchive,
    _priorCounters,
  );
  late final KPack? previousEdition = _readPredecessor(beforeCounters ?? this);
  late final KPack? beforeSignals = _beforeSignals(beforeCounters ?? this);
  KPack rulesForLog(String hash) {
    if (hash == rulesHash) return this;
    if (_standalone case final prior?) return prior.rulesForLog(hash);
    if (hash == _priorJapan && rulesHash != hash) {
      return beforeJapan ?? this;
    }
    if (hash == _priorManuscript && rulesHash != hash) {
      return beforeManuscript ?? this;
    }
    if (hash == _priorInterdiction && rulesHash != hash) {
      return beforeInterdiction ?? this;
    }
    if (hash == _priorSupply && rulesHash != hash) {
      return beforeSupply ?? this;
    }
    if (hash == _priorRally && rulesHash != hash) {
      return beforeRally ?? this;
    }
    if (hash == _priorSupport && rulesHash != hash) {
      return beforeSupport ?? this;
    }
    if (hash == _priorReinforcements && rulesHash != hash) {
      return beforeReinforcements ?? this;
    }
    if (hash == _priorConvert && rulesHash != hash) {
      return beforeConvert ?? this;
    }
    if (hash == _priorCounters && rulesHash != hash) {
      return beforeCounters ?? this;
    }
    return this;
  }

  late final KPack? beforeAllyRule =
      beforeSignals?.beforeAllyRule ?? _historicalRarity(this);
  Iterable<KPack> get historicPacks sync* {
    if (_standalone case final prior?) {
      if (prior.rulesHash != rulesHash) yield prior;
      yield* prior.historicPacks;
      return;
    }
    if (beforeJapan case final old?) yield old;
    if (beforeManuscript case final old?) yield old;
    if (beforeInterdiction case final old?) yield old;
    if (beforeSupply case final old?) yield old;
    if (beforeRally case final old?) yield old;
    if (beforeSupport case final old?) yield old;
    if (beforeReinforcements case final old?) yield old;
    if (beforeConvert case final old?) yield old;
    if (beforeCounters case final old?) yield old;
    if (beforeSignals case final old?) yield old;
    if (beforeAllyRule case final old?) yield old;
    if (previousEdition case final old?) yield old;
  }

  late final RuleBook rules = RuleBook(
    cards: readList(_table(files[_cards]!), CardDef.fromJson),
    keywords: files.containsKey(_keywords)
        ? readList(readJson(files[_keywords]!), ScriptKeyword.fromJson)
        : const [],
    factions: readList(readJson(files[_factions]!), Faction.fromJson),
  );

  late final Map<String, Map<String, String>> locales = Map.unmodifiable({
    for (final f in files.entries.where((f) => f.key.startsWith('locale/')))
      f.key.substring(7, f.key.length - 5): Map<String, String>.unmodifiable(
        asJson(_table(f.value)).cast<String, String>(),
      ),
  });

  late final Map<String, Appearance> appearances = Map.unmodifiable({
    if (files.containsKey(_appearance))
      for (final e in asJson(_table(files[_appearance]!)).entries)
        e.key: Appearance.fromJson(asJson(e.value)),
  });

  late final String rulesHash = hashJson({
    for (final e in files.entries.where((e) => e.key.startsWith('rules/')))
      e.key: _table(e.value),
  });

  // Archive IDs and saved games keep their existing keys. Only peers using
  // the changed death trigger need to distinguish pre-1.13.1 clients.
  late final String networkRulesHash =
      rules.cards.values.any((card) => card.maneuver == Maneuver.pk36)
      ? hashJson([rulesHash, 'pk36-positive-defense'])
      : rulesHash;

  // change() shares immutable byte views between revisions. Every external
  // input is first copied, so a changed asset must always be hashed afresh.
  static final _digests = Expando<String>('artwork digests');
  static String _contentDigest(Uint8List data) =>
      _digests[data] ??= hashBytes(data);

  late final String cosmeticHash = hashJson({
    for (final e in files.entries.where((e) => !e.key.startsWith('rules/')))
      e.key: _contentDigest(e.value),
  });

  Json get manifest => {
    'format': 1,
    'engine': rules.programmable ? 2 : 1,
    'id': id,
    'rulesHash': rulesHash,
    'cosmeticHash': cosmeticHash,
  };

  String? lookup(String key, [String locale = 'zh_CN']) {
    final text = locales[locale]?[key] ?? locales.values.firstOrNull?[key];
    // Published 1.16.0 workshop archives are already installed on devices.
    // Correct the original wording when displaying/editing that specific
    // legacy card, without changing or reimporting their manifest or saves.
    // User-authored descriptions and other maneuvers are left alone.
    if (key == 'text.china.pk36' &&
        text == '抵抗1。友方抵抗触发时，将友方总攻击力均分为伤害，打击所有敌方目标。亡计，将−2−2的复制加入手牌。' &&
        rules.resolve('china.pk36')?.maneuver == Maneuver.pk36) {
      return '抵抗1。友方抵抗触发时，将友方总攻击力均分为伤害，打击所有敌方目标。亡计：复制本牌，-2/-2 后防御大于 0 才加入手牌。';
    }
    return text;
  }

  String name(String id) => lookup('name.${RuleBook.printId(id)}') ?? id;
  String description(String id) {
    final raw = lookup('text.${RuleBook.printId(id)}') ?? '';
    final card = rules.resolve(id);
    if (card == null) return raw;
    final original = rules[RuleBook.printId(id)];
    final text = rules.definitions.isEmpty ? raw : rules.printed(original, raw);
    if (!id.startsWith(':')) return text;
    final added = card.traits.difference(original.traits);
    if (added.isEmpty && original.resistance == card.resistance) return text;
    return [
      for (final t in added.where((t) => t != Trait.resistance))
        lookup('trait.${t.name}') ?? t.name,
      if (card.resistance > original.resistance)
        '${rules.keywords['resistance']?.name ?? lookup('trait.resistance')} +${card.resistance - original.resistance}',
      if (text.isNotEmpty) text,
    ].join('\n');
  }

  Appearance style(String id) =>
      appearances[RuleBook.printId(id)] ?? const Appearance();
  Uint8List? artwork(String id) => files['assets/art/${style(id).art}'];
  Uint8List? sound(String id) => files['assets/sfx/$id.wav'];

  factory KPack.create({
    required String id,
    required RuleBook rules,
    required Map<String, Map<String, String>> locales,
    Map<String, Appearance> appearances = const {},
    Map<String, Uint8List> assets = const {},
  }) => KPack._checked(id, {
    ...assets,
    _cards: jsonBytes(rules.toJson()['cards']),
    if (rules.definitions.isNotEmpty)
      _keywords: jsonBytes(rules.toJson()['keywords']),
    _factions: jsonBytes(rules.toJson()['factions']),
    _appearance: jsonBytes(appearances.map((k, v) => MapEntry(k, v.toJson()))),
    for (final e in locales.entries) 'locale/${e.key}.json': jsonBytes(e.value),
  });

  /// Copy on write; never alter the active pack or an atlas referenced by other cards.
  KPack change(Map<String, Uint8List?> edits, {String? newId}) {
    final next = {...files};
    for (final entry in edits.entries) {
      if (entry.value == null) {
        next.remove(entry.key);
      } else {
        next[entry.key] = Uint8List.fromList(entry.value!).asUnmodifiableView();
      }
    }
    return KPack._checked(newId ?? id, next, owned: true);
  }

  /// The workshop adds temporary, uncollectible targets to a validated pack.
  /// A full-size source must still have room for the fixtures. Keep the same
  /// limits as other private overlays without changing archive import limits.
  KPack forTrial(
    Iterable<CardDef> table,
    Map<String, String> locale,
    Map<String, Appearance> looks,
  ) => KPack._checked(id, {
    ...files,
    _cards: jsonBytes(table.map((c) => c.toJson()).toList()),
    'locale/zh_CN.json': jsonBytes(locale),
    _appearance: jsonBytes(looks.map((k, v) => MapEntry(k, v.toJson()))),
  }, standalone: this);

  static Uint8List? _encodeKeywords(Iterable<ScriptKeyword> definitions) =>
      definitions.isEmpty
      ? null
      : jsonBytes(definitions.map((k) => k.toJson()).toList());

  /// Validate a library revision together with every affected card. No
  /// intermediate pack with missing or out-of-range bindings can be saved.
  KPack withKeywords(
    Iterable<ScriptKeyword> definitions, {
    Map<String, CardDef> bindings = const {},
  }) {
    for (final e in bindings.entries) {
      if (!rules.cards.containsKey(e.key) || e.value.id != e.key) {
        throw const FormatException('Unknown keyword binding');
      }
    }
    final localized = <String, String>{};
    for (final c in bindings.values) {
      final key = 'text.${c.id}';
      final old = locales['zh_CN']?[key];
      if (old == null) continue;
      final text = KeywordLibrary.rebindText(rules[c.id], c, old);
      if (text != old) localized[key] = text;
    }
    return change({
      if (localized.isNotEmpty)
        'locale/zh_CN.json': jsonBytes({...?locales['zh_CN'], ...localized}),
      _keywords: _encodeKeywords(definitions),
      if (bindings.isNotEmpty)
        _cards: jsonBytes([
          for (final c in rules.cards.values) (bindings[c.id] ?? c).toJson(),
        ]),
    });
  }

  KPack withCard(
    CardDef card, {
    required String title,
    required String text,
    required Appearance appearance,
    Uint8List? image,
    bool? generatedText,
    Iterable<ScriptKeyword>? definitions,
  }) {
    final cards = {...rules.cards, card.id: card};
    final existing = rules.cards[card.id];
    final locale = {
      ...?locales['zh_CN'],
      'name.${card.id}': title,
      'text.${card.id}': KeywordLibrary.rebindText(existing, card, text),
    };
    final flag = 'auto.${card.id}';
    if (generatedText == true) {
      locale[flag] = '1';
    } else if (generatedText == false) {
      locale.remove(flag);
    }
    // Preserve the exact representation of imported rules on cosmetic edits.
    final sameRules =
        existing != null &&
        canonicalJson(existing.toJson()) == canonicalJson(card.toJson());
    return change({
      if (definitions != null) _keywords: _encodeKeywords(definitions),
      if (!sameRules)
        _cards: jsonBytes(cards.values.map((c) => c.toJson()).toList()),
      'locale/zh_CN.json': jsonBytes(locale),
      _appearance: jsonBytes(
        {
          ...appearances,
          card.id: appearance,
        }.map((key, value) => MapEntry(key, value.toJson())),
      ),
      if (style(card.id).art != appearance.art) ..._pruneImage(card.id),
      'assets/art/${appearance.art}': ?image,
    });
  }

  Map<String, Uint8List?> _pruneImage(String id) {
    final previous = style(id).art;
    if (!RegExp(r'^custom-[0-9a-f]{64}\.img$').hasMatch(previous)) return {};
    if (appearances.entries.any(
      (e) => e.key != id && e.value.art == previous,
    )) {
      return {};
    }
    return {'assets/art/$previous': null};
  }

  KPack withoutCard(String cardId) {
    final next = {...rules.cards}..remove(cardId);
    final styles = {...appearances}..remove(cardId);
    final edits = <String, Uint8List?>{
      _cards: jsonBytes(next.values.map((c) => c.toJson()).toList()),
      _appearance: jsonBytes(styles.map((k, v) => MapEntry(k, v.toJson()))),
      ..._pruneImage(cardId),
    };
    for (final locale in locales.entries) {
      final words = {...locale.value}
        ..remove('name.$cardId')
        ..remove('text.$cardId')
        ..remove('auto.$cardId');
      edits['locale/${locale.key}.json'] = jsonBytes(words);
    }
    return change(edits);
  }

  static KPack _checked(
    String id,
    Map<String, Uint8List> files, {
    bool owned = false,
    bool historical = false,
    bool composed = false,
    KPack? standalone,
  }) {
    final combined = composed || standalone != null;
    final byteLimit = combined ? combinedByteLimit : 48 * _mb;
    final appearanceLimit = combined ? combinedStyleLimit : styleLimit;
    if (!CardLinter.identifier.hasMatch(id) ||
        !files.containsKey(_cards) ||
        !files.containsKey(_factions) ||
        files.length > (combined ? 1024 : 256)) {
      throw const FormatException('Invalid pack structure');
    }
    var total = 0;
    for (final entry in files.entries) {
      _validatePath(entry.key);
      total += entry.value.length;
      if (entry.value.length > 8 * _mb || total > byteLimit) {
        throw const FormatException('Pack size limit');
      }
    }
    final pack = KPack._(
      id,
      Map.unmodifiable(
        owned
            ? files
            : {
                for (final e in files.entries)
                  e.key: Uint8List.fromList(e.value).asUnmodifiableView(),
              },
      ),
      standalone,
      combined,
    );
    if (pack.locales.isEmpty || pack.appearances.length > appearanceLimit) {
      throw const FormatException('Invalid locale or appearance');
    }
    for (final path in files.keys.where((p) => p.startsWith(_iconDir))) {
      if (!pack.rules.factions.keys.any((id) => path == _iconPath(id)) ||
          !_isFactionIcon(files[path]!)) {
        throw const FormatException('Invalid faction icon');
      }
    }
    final issues = const CardLinter()
        .check(pack.rules, composed: combined)
        .where(
          (i) => i.isError && !(historical && i.code == 'rarity.allyElite'),
        );
    if (issues.isNotEmpty) throw FormatException(issues.first.toString());
    return pack;
  }

  static void _validatePath(String name) {
    if (name.length > 180 ||
        name.contains('..') ||
        !RegExp(
          r'^(?:(?:rules|locale)/[a-zA-Z0-9_.-]+\.json|assets/(?:[a-zA-Z0-9_.-]+/)*[a-zA-Z0-9_.-]+)$',
        ).hasMatch(name)) {
      throw FormatException('Invalid pack entry: $name');
    }
  }

  Uint8List encode() {
    final archive = Archive();
    final entries = {_manifest: jsonBytes(manifest), ...files};
    for (final name in entries.keys.toList()..sort()) {
      final file = ArchiveFile.bytes(name, entries[name]!);
      if (name.startsWith('assets/art/')) {
        file.compression = CompressionType.none;
      }
      archive.addFile(file);
    }
    return ZipEncoder().encodeBytes(archive, modified: DateTime.utc(2000));
  }

  factory KPack.decode(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > 50 * _mb) {
      throw const FormatException('Pack size limit');
    }
    try {
      var total = 0;
      final files = <String, Uint8List>{};
      final seen = <String>{};
      final archive = ZipDecoder().decodeBytes(
        bytes,
        verify: true,
        callback: (f) {
          total += f.size;
          if (!seen.add(f.name) ||
              seen.length > 300 ||
              f.isSymbolicLink ||
              f.size > 8 * _mb ||
              total > 49 * _mb) {
            throw const FormatException('Invalid ZIP entry or size');
          }
          if (f.isDirectory) {
            if (f.name.startsWith('/') ||
                f.name.contains('..') ||
                f.name.contains('\\')) {
              throw const FormatException('Invalid directory');
            }
            return;
          }
          if (f.name != _manifest) _validatePath(f.name);
        },
      );
      for (final f in archive.files.where((f) => f.isFile)) {
        final data = f.content;
        if (data.length != f.size) {
          throw const FormatException('Invalid ZIP length');
        }
        files[f.name] = Uint8List.fromList(data).asUnmodifiableView();
      }
      final manifest = asJson(readJson(files.remove(_manifest)!));
      if (manifest['format'] != 1 ||
          !const {1, 2}.contains(manifest['engine'])) {
        throw const FormatException('Incompatible engine version');
      }
      final pack = KPack._checked(
        manifest['id'] as String,
        files,
        owned: true,
        historical: true,
      );
      if (manifest['engine'] != pack.manifest['engine']) {
        throw const FormatException('Incompatible script engine');
      }
      if (pack.rulesHash != manifest['rulesHash']) {
        throw const FormatException('rulesHash mismatch');
      }
      if (pack.cosmeticHash != manifest['cosmeticHash']) {
        throw const FormatException('cosmeticHash mismatch');
      }
      return _upgradeAllyElites(pack);
    } on FormatException {
      rethrow;
    } catch (error) {
      throw FormatException('Invalid .kpack (${error.runtimeType})');
    }
  }
}

/// Bounded in-memory cache on all targets, including browsers. Nothing is
/// unpacked to a caller-supplied filesystem path.
final class PackCache {
  final _entries = <String, KPack>{};

  KPack load(Uint8List bytes) {
    final digest = hashBytes(bytes);
    final pack = _entries.remove(digest) ?? KPack.decode(bytes);
    _entries[digest] = pack;
    while (_entries.length > 2) {
      _entries.remove(_entries.keys.first);
    }
    return pack;
  }
}
