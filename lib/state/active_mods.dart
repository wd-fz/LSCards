part of 'pack_shelf.dart';

/// Slots belong to this device. The order of selection is presentation only.
/// Composition is ordered by portable package ID in KPack.withMods.
final class ActiveMods {
  static const empty = ActiveMods._([], []);
  const ActiveMods._(this.personal, this.official);

  final List<ModEntry> personal;
  final List<OfficialInstall> official;
  int get length => personal.length + official.length;
  bool get mixed => length > 1;
  bool contains(String slot) =>
      personal.any((v) => v.slot == slot) ||
      official.any((v) => v.slot == slot);
  bool selected(String key) => official.any((v) => v.key == key);
  OfficialInstall? install(String slot) =>
      official.where((v) => v.slot == slot).firstOrNull;

  List<String> get _members => [
    for (final item in personal) item.slot,
    for (final item in official) item.slot,
  ]..sort();

  List<String> get _keys => [
    for (final item in personal) item.slot,
    for (final item in official) item.key,
  ];

  String? get scope => switch (length) {
    0 => null,
    1 => personal.firstOrNull?.slot ?? official.single.slot,
    _ => _groupScope(_members),
  };

  ActiveMods _change({
    ModEntry? local,
    OfficialInstall? release,
    String? remove,
  }) {
    final id = local?.profile.id ?? release?.release.info.id;
    final slug = release?.release.info.slug;
    return ActiveMods._(
      List.unmodifiable([
        for (final v in personal)
          if (v.slot != remove && v.slot != local?.slot && v.profile.id != id)
            v,
        ?local,
      ]),
      List.unmodifiable([
        for (final v in official)
          if (v.slot != remove &&
              v.release.info.slug != slug &&
              v.release.info.id != id)
            v,
        ?release,
      ]),
    );
  }

  // Single selections use the original v1 fields byte for byte. An old
  // client seeing a mixed library will open stock, never a partial ruleset.
  Json get _fields => {
    'active': mixed ? null : personal.firstOrNull?.slot,
    if (!mixed && official.isNotEmpty) 'activeOfficial': official.single.key,
    if (mixed) 'enabled': _keys,
  };

  static ActiveMods _parse(
    List<Object?> keys,
    List<ModEntry> mods,
    List<OfficialInstall> installs,
  ) {
    final entries = {for (final v in mods) v.slot: v};
    final releases = {for (final v in installs) v.key: v};
    final locals = <ModEntry>[];
    final official = <OfficialInstall>[];
    final ids = <String>{}, slugs = <String>{};
    for (final key in keys) {
      final entry = entries[key];
      final item = releases[key];
      if (entry != null && ids.add(entry.profile.id)) {
        locals.add(entry);
      } else if (item != null &&
          ids.add(item.release.info.id) &&
          slugs.add(item.release.info.slug)) {
        official.add(item);
      } else {
        throw const FormatException('Invalid active mod reference');
      }
    }
    return ActiveMods._(List.unmodifiable(locals), List.unmodifiable(official));
  }
}

String _groupScope(List<String> sorted) => 'mix-${hashJson(sorted)}';

/// Keep the information needed to protect checkpoints and reconnect tickets
/// even when this combination has been switched off. No user-supplied path.
final class _Group {
  const _Group(this.members, this.hash);
  final List<String> members;
  final String hash;
  String get scope => _groupScope(members);

  factory _Group.read(Json data) {
    final slots = (data['members'] as List).cast<String>().toList()..sort();
    final hash = data['rules'] as String;
    if (slots.length < 2 ||
        slots.toSet().length != slots.length ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
        !slots.every(
          (slot) =>
              slot == _legacy ||
              slot == PackRepository.webSlot ||
              _keyPattern.hasMatch(slot) ||
              RegExp(r'^official-[0-9a-f]{64}$').hasMatch(slot),
        )) {
      throw const FormatException('Invalid mod group');
    }
    return _Group(slots, hash);
  }
  Json toJson() => {'members': members, 'rules': hash};
}
