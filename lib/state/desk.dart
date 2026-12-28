import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../deck/deck.dart';
import '../deck/library.dart';
import '../deck/presets.dart';
import '../pack/kpack.dart';
import 'match_controller.dart';
import 'pack_shelf.dart';
import 'session.dart';
import 'store.dart';
import 'vault.dart';

final resourcesProvider = Provider<GameResources>(
  (ref) => throw StateError('No resources'),
);
final deskProvider = NotifierProvider<DeskController, Desk>(DeskController.new);

final class GameResources {
  const GameResources(
    this.base,
    this.store,
    this.initial,
    this.repository,
    this.restoreFailed,
  );

  final KPack base;
  final LocalStore store;
  final Desk initial;
  final PackRepository repository;
  final bool restoreFailed;

  static Future<GameResources> load(
    KPack base,
    LocalStore store, {
    KPack? active,
    PackRepository? repository,
  }) async {
    final repo = repository ?? PackRepository(MemoryShelf());
    var failed = false;
    var builtIn = base;
    KPack? selected;
    try {
      selected = await repo.read();
      active ??= selected;
      if (selected != null && repo.entry(repo.activeSlot!).legacy) {
        await _migrateLegacy(store, repo.activeSlot!, selected);
      }
    } catch (_) {
      failed = true;
    }
    try {
      builtIn = await repo.loadBuiltIn(base, repo.addons);
    } catch (_) {
      failed = true;
    }
    try {
      if (active != null) active = builtIn.withMod(active);
    } catch (_) {
      active = null;
      failed = true;
    }
    return GameResources(
      base,
      store,
      await Desk.read(
        active ?? builtIn,
        store,
        builtIn: builtIn,
        mods: repo.mods,
        slot: active == null ? null : repo.activeSlot,
      ),
      repo,
      failed,
    );
  }
}

/// The old editor shared keys with the built-in pack. Copy existing data
/// exactly once and leave the originals alone for users returning to stock.
Future<void> _migrateLegacy(LocalStore store, String slot, KPack pack) async {
  final destination = ModStore(store, slot);
  if (await destination.get('migrated') == '1') return;
  for (final key in {
    'decks.v1.${pack.id}',
    for (final edition in [pack, ...pack.historicPacks]) ...{
      'matches.v2.${edition.rulesHash}',
      'matches.v2.${edition.rulesHash}.active',
    },
  }) {
    final old = await store.get(key);
    if (old != null && await destination.get(key) == null) {
      await destination.put(key, old);
    }
  }
  await destination.put('migrated', '1');
}

enum Motion { standard, quick, instant }

typedef DisplayOptions = ({
  Motion speed,
  double volume,
  bool? reduce,
  double scale,
});

Future<DisplayOptions> readDisplay(LocalStore store, bool legacyFast) async {
  final speed = await store.get('animation');
  final scale = await store.get('textSize');
  final volume = int.tryParse(await store.get('fxVolume') ?? '') ?? 100;
  return (
    speed:
        Motion.values.where((m) => m.name == speed).firstOrNull ??
        (legacyFast ? Motion.instant : Motion.standard),
    volume: volume.clamp(0, 100) / 100,
    scale: switch (scale) {
      '1.4' => 1.4,
      '2.0' => 2.0,
      _ => 1.0,
    },
    reduce: switch (await store.get('reduceMotion')) {
      'on' => true,
      'off' => false,
      _ => null,
    },
  );
}

final class Desk {
  Desk._(
    this.pack,
    this.builtIn,
    this.saved,
    this.stats,
    this.pending,
    this.summary,
    this.lastSetup,
    this.sound,
    this.display,
    this.mods,
    this.slot,
  );

  final List<ModEntry> mods;
  final String? slot;

  final KPack pack, builtIn;
  final List<Deck> saved;
  final Statistics stats;
  final bool pending, sound;
  final PendingSummary? summary;
  final Map<String, dynamic>? lastSetup;
  final DisplayOptions display;
  double get volume => display.volume;
  bool get fast => display.speed == Motion.instant;

  late final List<Deck> starters = List.unmodifiable([
    for (final id in pack.rules.mainFactions.map((f) => f.id))
      Deck.starter(pack.rules, id, pack.name(id)),
    ...presets(pack),
  ]);

  List<Deck> get playable => [
    for (final d in [...saved, ...starters])
      if (d.inspect(pack.rules).isEmpty) d,
  ];

  static Future<Desk> read(
    KPack pack,
    LocalStore store, {
    KPack? builtIn,
    List<ModEntry> mods = const [],
    String? slot,
  }) async {
    final local = ModStore.scope(store, slot);
    final vault = BattleVault(local, pack);
    Future<T> or<T>(Future<T> Function() read, T fallback) async {
      try {
        return await read();
      } catch (_) {
        return fallback;
      }
    }

    final decks = await or<List<Deck>>(
      DeckLibrary(local, pack.id, pack.rules).load,
      [],
    );
    final stats = await or<Statistics>(vault.stats, (
      wins: 0,
      losses: 0,
      hotseat: 0,
      recent: [],
    ));
    final pending = await or(vault.hasPending, false);
    final sound = await or(
      () async => (await store.get('sound')) != 'off',
      true,
    );
    final fast = await or(() async => (await store.get('fast')) == 'on', false);
    return Desk._(
      pack,
      builtIn ?? pack,
      List.unmodifiable(decks),
      stats,
      pending,
      pending ? await or<PendingSummary?>(vault.summary, null) : null,
      await or<Map<String, dynamic>?>(
        () async =>
            jsonDecode(await local.get('setup.v1') ?? 'null')
                as Map<String, dynamic>?,
        null,
      ),
      sound,
      await or<DisplayOptions>(() => readDisplay(store, fast), (
        speed: fast ? Motion.instant : Motion.standard,
        volume: 1.0,
        scale: 1.0,
        reduce: null,
      )),
      List.unmodifiable(mods),
      slot,
    );
  }
}

final class DeskController extends Notifier<Desk> {
  @override
  Desk build() => ref.watch(resourcesProvider).initial;

  LocalStore get _store => ref.read(resourcesProvider).store;
  PackRepository get _repo => ref.read(resourcesProvider).repository;
  LocalStore get _local => ModStore.scope(_store, state.slot);
  DeckLibrary get _decks =>
      DeckLibrary(_local, state.pack.id, state.pack.rules);
  BattleVault get _vault => BattleVault(_local, state.pack);

  Future<void> refresh({KPack? pack, KPack? builtIn}) async {
    final next = await Desk.read(
      pack ?? state.pack,
      _store,
      builtIn: builtIn ?? state.builtIn,
      mods: _repo.mods,
      slot: pack == null ? state.slot : _repo.activeSlot,
    );
    if (ref.mounted) state = next;
  }

  Future<ModEntry> addMod(KPack pack) async {
    final entry = await _repo.add(pack);
    if (ref.mounted) await refresh();
    return entry;
  }

  /// Inactive mods can still have their own live games. Check the original
  /// rules in the correct local slot before editing either kind of mod.
  Future<bool> hasModCheckpoint(ModEntry entry, KPack original) => BattleVault(
    ModStore(_store, entry.slot),
    state.builtIn.withMod(original),
  ).hasPending();

  Future<ModEntry> saveMod(ModEntry old, KPack pack) async {
    final repo = _repo;
    final combined = old.slot == state.slot
        ? state.builtIn.withMod(pack)
        : null;
    await repo.update(old, pack);
    if (ref.mounted) await refresh(pack: combined);
    return repo.entry(old.slot);
  }

  Future<void> setAddon(FactionAddon addon, bool enabled) async {
    final repo = _repo;
    final choices = {...repo.addons};
    if (enabled) {
      choices.add(addon);
    } else {
      choices.remove(addon);
    }
    final slot = state.slot;
    final base = await repo.loadBuiltIn(
      ref.read(resourcesProvider).base,
      choices,
    );
    final next = slot == null ? base : base.withMod(await repo.open(slot));
    // Validate the entire combination before switching the durable catalog.
    await repo.setAddons(choices);
    if (ref.mounted) await refresh(pack: next, builtIn: base);
  }

  Future<void> selectMod(String? slot) async {
    final base = state.builtIn;
    final pack = await _repo.select(slot, builtIn: base);
    if (ref.mounted) await refresh(pack: pack ?? base);
  }

  Future<void> deleteMod(String slot) async {
    final base = state.builtIn;
    final local = ModStore(_store, slot);
    await _repo.remove(slot);
    if (ref.mounted) await refresh(pack: state.slot == slot ? base : null);
    await local.purge();
  }

  Future<void> settings({
    bool? sound,
    bool? fast,
    Motion? speed,
    double? volume,
    double? scale,
    String? reduction,
  }) async {
    if (sound != null) await _store.put('sound', sound ? 'on' : 'off');
    if (fast != null) speed = fast ? Motion.instant : Motion.standard;
    if (speed != null) {
      await _store.put('fast', speed == Motion.instant ? 'on' : 'off');
      await _store.put('animation', speed.name);
    }
    if (volume != null) {
      await _store.put(
        'fxVolume',
        (volume.clamp(0, 1) * 100).round().toString(),
      );
    }
    if (scale != null) await _store.put('textSize', scale.toString());
    if (reduction != null) await _store.put('reduceMotion', reduction);
    await refresh();
  }

  Future<void> saveDeck(Deck deck, {String? replace}) async {
    await _decks.save(deck, replace: replace);
    await refresh();
  }

  Future<void> deleteDeck(String name) async {
    await _decks.remove(name);
    await refresh();
  }

  Future<void> remember(Map<String, dynamic> setup) =>
      _local.put('setup.v1', jsonEncode(setup));

  Future<PlaySession> start(Lineup setup) async {
    final session = PlaySession.start(state.pack, setup, vault: _vault);
    await session.checkpoint();
    return session;
  }

  Future<PlaySession> resume() async {
    final log = await _vault.pending();
    if (log == null) throw const FormatException('Missing save');
    return PlaySession.resume(state.pack, log, _vault);
  }

  Future<void> discard() async {
    await _vault.discardPending();
    await refresh();
  }

  ReplayTimeline openReplay(String code) {
    final log = MatchLog.decode(code);
    final replay = ReplayTimeline.verify(state.pack, log);
    if (replay.winner == null) throw const FormatException('Incomplete replay');
    return replay;
  }
}
