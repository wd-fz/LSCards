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
  });

  final CardDef card;
  final String title, text;
  final bool automatic;
  final Appearance look;
  final Uint8List? image;

  factory CardDraft.load(KPack pack, String id) => CardDraft(
    card: pack.rules[id],
    title: pack.name(id),
    text: pack.description(id),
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
  }) => CardDraft(
    card: card ?? this.card,
    title: title ?? this.title,
    text: text ?? this.text,
    automatic: automatic ?? this.automatic,
    look: look ?? this.look,
    image: clearImage ? null : image ?? this.image,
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

  CardDraft kind(CardKind kind) {
    final isUnit = kind.isUnit;
    final ability = card.abilities;
    final spell = kind == CardKind.counter || kind == CardKind.order;
    return copyWith(
      card: card.copyWith(
        kind: kind,
        token: isUnit && card.token,
        health: isUnit ? card.health.clamp(1, 30) : 0,
        attack: isUnit ? (card.kind.isUnit ? card.attack : 1) : 0,
        operation: isUnit ? (card.kind.isUnit ? card.operation : 1) : 0,
        traits: isUnit ? card.traits : const [],
        armor: isUnit ? card.armor : 0,
        abilities: ability.isEmpty && spell ? [defaultAbility(kind)] : ability,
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
    if (title.trim().isEmpty || title.length > 64) error('name.invalid');
    if (!automatic && text.length > 2048) error('description.long');
    final draft = RuleBook(
      factions: pack.rules.factions.values,
      cards: {...pack.rules.cards, id: card}.values,
    );
    issues.addAll(const CardLinter().check(draft));
    return issues;
  }

  KPack apply(KPack pack, String description) => pack.withCard(
    card,
    title: title.trim(),
    text: automatic ? description : text,
    appearance: look,
    image: image,
    generatedText: automatic,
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
    return compressCode('LSC1', {
      'card': card.toJson(),
      'title': title,
      'automatic': automatic,
      'text': text,
      'look': look.toJson(),
      if (include) 'image': base64.encode(data),
    });
  }

  factory CardDraft.fromCode(String input, {KPack? pack, KPack? base}) {
    try {
      final json = expandCode('LSC1', input, limit: 12 * 1024 * 1024);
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
        card: CardDef.fromJson(asJson(json['card'])),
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
