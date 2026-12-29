import 'dart:convert';
import 'dart:typed_data';

import '../core/core.dart';
import 'kpack.dart';
import 'share_code.dart';

/// Working copy for one editor tab. Artwork and immutable rules are shared
/// between history entries. No hash or ZIP processing occurs while typing.
final class CardDraft {
  const CardDraft({
    required this.card,
    required this.title,
    this.automatic = true,
    this.text = '',
    this.look = const Appearance(),
    this.image,
    this.definitions,
  });

  final CardDef card;
  final String title, text;
  final bool automatic;
  final Appearance look;
  final Uint8List? image;

  /// null keeps the stored library. A staged list and this card form one
  /// undoable transaction, even when a new card creates its own keyword.
  final List<ScriptKeyword>? definitions;
  RuleBook book(KPack pack) =>
      pack.rules.editing(card: card, library: definitions);

  CardDraft withId(String id) => copyWith(
    card: card.copyWith(id: id, script: card.program.replaceCard(card.id, id)),
  );

  CardDraft withProgram(String code) => copyWith(
    card: card.copyWith(
      script: code,
      // Remove only the untouched example inserted by a kind switch.
      abilities: hasStarter && code.isNotEmpty ? const [] : card.abilities,
    ),
  );

  bool get invalidTitle => title.trim().isEmpty || title.length > 64;
  bool get invalidDescription => !automatic && text.length > 2048;

  factory CardDraft.load(KPack pack, String id) => CardDraft(
    card: pack.rules[id],
    title: pack.name(id),
    text: pack.lookup('text.$id') ?? '',
    automatic: pack.lookup('auto.$id') == '1',
    look: pack.style(id),
  );

  static String freeId(KPack pack) {
    for (var i = 1; ; i++) {
      final id = 'custom.$i';
      if (!pack.rules.cards.containsKey(id) &&
          !pack.rules.factions.containsKey(id) &&
          id != pack.id) {
        return id;
      }
    }
  }

  factory CardDraft.newUnit(KPack pack, String title, {String? faction}) =>
      CardDraft(
        card: CardDef(
          id: freeId(pack),
          faction: faction ?? pack.rules.factions.keys.first,
          kind: CardKind.infantry,
          cost: 2,
          operation: 1,
          attack: 2,
          health: 3,
        ),
        title: title,
      );

  CardDraft copyWith({
    CardDef? card,
    String? title,
    String? text,
    bool? automatic,
    Appearance? look,
    Uint8List? image,
    bool clearImage = false,
    Iterable<ScriptKeyword>? definitions,
  }) => CardDraft(
    card: card ?? this.card,
    title: title ?? this.title,
    text: text ?? this.text,
    automatic: automatic ?? this.automatic,
    look: look ?? this.look,
    image: clearImage ? null : image ?? this.image,
    definitions: definitions == null
        ? this.definitions
        : List.unmodifiable(definitions),
  );

  /// A card imported from another mod can be reassigned in the same way
  /// as a local draft. HQs are bound to a faction's headquarters slot.
  CardDraft forFaction(KPack pack, String faction) {
    if (card.kind == CardKind.headquarters ||
        !pack.rules.factions.containsKey(faction)) {
      throw const FormatException('Invalid reassignment');
    }
    final ally = pack.rules.factions[faction]!.allyOnly;
    return copyWith(
      card: card.copyWith(
        faction: faction,
        exile:
            faction != card.exile && pack.rules.factions.containsKey(card.exile)
            ? card.exile
            : '',
        rarity: ally && card.rarity == Rarity.elite
            ? Rarity.special
            : card.rarity,
      ),
    );
  }

  CardDraft useImage(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
      throw const FormatException('Image size');
    }
    final key = 'custom-${hashBytes(bytes)}.img';
    return copyWith(
      image: bytes.asUnmodifiableView(),
      look: Appearance(
        art: key,
        ink: look.ink,
        vignette: look.vignette,
        foil: look.foil,
      ),
    );
  }

  /// Do not silently import cards referenced by summons or conversions.
  static bool canUseTemplate(KPack target, CardDef card) =>
      card.collectible &&
      card.dependencies.every(
        (id) => id == card.id || target.rules.cards.containsKey(id),
      ) &&
      card.keywords.keys.every(target.rules.knownKeyword) &&
      card.program.keywords.every(target.rules.knownKeyword) &&
      card.referencedFactions.every(target.rules.factions.containsKey) &&
      (card.maneuver?.supportedBy(target.rules.cards.containsKey) ?? true) &&
      card.abilities.expand((a) => a.effects).every((effect) {
        if (!effect.referencesCard) return true;
        final result = target.rules.cards[effect.token];
        if (result == null || result.kind == CardKind.headquarters) {
          return false;
        }
        if (effect.type == EffectType.summon) {
          return result.token && result.kind.isUnit;
        }
        return effect.type == EffectType.create ||
            effect.type == EffectType.shuffleIn ||
            !effect.scope.board ||
            result.kind.isUnit;
      });

  factory CardDraft.fromTemplate({
    required KPack source,
    required String id,
    required KPack target,
    required String faction,
    required String title,
    required bool builtIn,
  }) {
    final model = CardDraft.load(source, id);
    if (!canUseTemplate(target, model.card)) {
      throw const FormatException('Unsupported template');
    }
    final copy = model
        .copyWith(
          title: title,
          card: model.withId(freeId(target)).card,
          automatic:
              model.card.maneuver == null && (builtIn || model.automatic),
          text: model.card.maneuver == null && (builtIn || model.automatic)
              ? ''
              : model.text,
        )
        .forFaction(target, faction);
    return copy.reuseArtwork(target, source, id);
  }

  /// Preserve the selected atlas cell and camera. Stage missing bytes in the
  /// draft only, and never replace an unrelated atlas with the same filename.
  CardDraft reuseArtwork(KPack target, KPack source, String id) {
    var next = source
        .style(id)
        .copyWith(foil: look.foil, ink: look.ink, vignette: look.vignette);
    final path = 'assets/art/${next.art}';
    final local = target.files[path];
    final bytes = source.files[path];
    Uint8List? staged;
    if (bytes != null && !identical(bytes, local)) {
      if (local == null) {
        staged = bytes;
      } else {
        final hash = hashBytes(bytes);
        if (hash != hashBytes(local)) {
          next = next.copyWith(art: 'custom-$hash.img');
          staged = bytes;
        }
      }
    }
    return copyWith(look: next, image: staged, clearImage: staged == null);
  }

  // Identity distinguishes the editor's untouched starter from an authored
  // or saved ability that happens to deal exactly one damage.
  static final _starters = {
    for (final kind in [CardKind.order, CardKind.counter])
      kind: defaultAbility(kind),
  };

  bool get hasStarter =>
      card.abilities.length == 1 &&
      identical(card.abilities.single, _starters[card.kind]);

  CardDraft kind(CardKind kind) {
    if (kind == card.kind) return this;
    final isUnit = kind.isUnit;
    final ability = card.abilities;
    final initial = hasStarter;
    return copyWith(
      card: card.copyWith(
        kind: kind,
        removeManeuver: !(card.maneuver?.accepts(kind) ?? true),
        token: (isUnit || kind == CardKind.order) && card.token,
        health: isUnit ? card.health.clamp(1, 30) : 0,
        attack: isUnit ? (card.kind.isUnit ? card.attack : 1) : 0,
        operation: isUnit ? (card.kind.isUnit ? card.operation : 1) : 0,
        traits: isUnit ? card.traits : const [],
        armor: isUnit ? card.armor : 0,
        resistance: isUnit ? card.resistance : 0,
        abilities:
            (initial || ability.isEmpty) &&
                card.script.isEmpty &&
                card.keywords.isEmpty
            ? [?_starters[kind]]
            : ability,
      ),
    );
  }

  static Ability defaultAbility(CardKind kind) => kind == CardKind.counter
      ? Ability(Trigger.enemyPlay, [const Effect(EffectType.cancel)])
      : Ability(Trigger.deploy, [
          const Effect(EffectType.damage, selector: Selector(Target.enemyHq)),
        ]);

  /// Check all definitions so changes to a token are diagnosed at every
  /// summoning card before replacing the active pack.
  List<Diagnostic> inspect(KPack pack, {String? replacing}) {
    final id = card.id;
    final issues = <Diagnostic>[];
    void error(String code) => issues.add(Diagnostic(id, code, Severity.error));
    if (id != replacing && pack.rules.cards.containsKey(id) ||
        pack.rules.factions.containsKey(id) ||
        id == pack.id) {
      error('id.duplicate');
    }
    if (invalidTitle) error('name.invalid');
    if (invalidDescription) error('description.long');
    issues.addAll(const CardLinter().check(book(pack)));
    return issues;
  }

  KPack apply(KPack pack, String description) => pack.withCard(
    card,
    title: title.trim(),
    text: automatic ? description : text,
    appearance: look,
    image: image,
    generatedText: automatic,
    definitions: definitions,
  );

  /// A reference to the bundled atlas avoids putting several megabytes into a
  /// chat message. All user-supplied image bytes travel with the card.
  String share(KPack pack, KPack base) {
    final path = 'assets/art/${look.art}';
    final data = image ?? pack.files[path];
    final bundled = base.files[path];
    final include =
        data != null &&
        (bundled == null ||
            !identical(data, bundled) && hashBytes(data) != hashBytes(bundled));
    final rules = book(pack);
    final used = rules.closure(card);
    final exported = [
      for (final k in rules.definitions.values)
        if (used.contains(k.id)) k.toJson(),
    ];
    return compressCode(
      card.programmable || exported.isNotEmpty ? 'LSC2' : 'LSC1',
      {
        if (exported.isNotEmpty) 'keywords': exported,
        'card': card.toJson(),
        'title': title,
        'automatic': automatic,
        'text': text,
        'look': look.toJson(),
        if (include) 'image': base64.encode(data),
      },
    );
  }

  factory CardDraft.fromCode(String input, {KPack? pack, KPack? base}) {
    try {
      final scripted = input.trim().startsWith('LSC2.');
      final json = expandCode(
        scripted ? 'LSC2' : 'LSC1',
        input,
        limit: 12 * 1024 * 1024,
      );
      final card = CardDef.fromJson(asJson(json['card']));
      final defs = readList(json['keywords'] ?? [], ScriptKeyword.fromJson);
      if (!scripted && (card.programmable || defs.isNotEmpty) ||
          !card.program.valid ||
          defs.length > KeywordLibrary.maxDefinitions) {
        throw const FormatException('Invalid card program');
      }
      final target =
          pack?.rules ?? RuleBook(cards: const [], factions: const []);
      final staged = defs.isEmpty ? null : target.mergeShared(card, defs);
      var look = Appearance.fromJson(asJson(json['look']));
      final raw = json['image'] as String?;
      Uint8List? bytes = raw == null ? null : base64.decode(raw);
      // A reference-only code can predate the built-in atlas conversion.
      // Keep an exact match (including custom packs and embedded pictures).
      if (bytes == null &&
          pack != null &&
          look.art.endsWith('.png') &&
          !pack.files.containsKey('assets/art/${look.art}')) {
        final alternate = '${look.art.substring(0, look.art.length - 4)}.webp';
        if (pack.files.containsKey('assets/art/$alternate') ||
            base?.files.containsKey('assets/art/$alternate') == true) {
          look = look.copyWith(art: alternate);
        }
      }
      // A standalone mod carries only the atlases it uses. A reference-only
      // share code can still point to another atlas in the installed game.
      // Stage it inside the draft so cancel never modifies the target pack.
      if (bytes == null &&
          base != null &&
          pack != null &&
          look.art.isNotEmpty) {
        final path = 'assets/art/${look.art}';
        final builtIn = base.files[path];
        final local = pack.files[path];
        if (builtIn != null &&
            (local == null ||
                !identical(local, builtIn) &&
                    hashBytes(local) != hashBytes(builtIn))) {
          bytes = builtIn;
        }
      }
      if (bytes != null) {
        if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
          throw const FormatException('Image size');
        }
        // Do not allow any image to replace a local atlas of the same name.
        if (raw != null ||
            pack?.files.containsKey('assets/art/${look.art}') == true) {
          look = look.copyWith(art: 'custom-${hashBytes(bytes)}.img');
        }
      }
      if (look.art.contains('..') || look.art.length > 150) {
        throw const FormatException('Invalid art reference');
      }
      return CardDraft(
        card: card,
        definitions: staged,
        title: json['title'] as String,
        text: json['text'] as String,
        automatic: json['automatic'] as bool,
        look: look,
        image: bytes?.asUnmodifiableView(),
      );
    } catch (_) {
      throw const FormatException('Invalid card code');
    }
  }
}
