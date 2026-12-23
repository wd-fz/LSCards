import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../deck/deck.dart';
import '../deck/library.dart';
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
    try {
      active ??= await repo.read();
    } catch (_) {
      failed = true;
    }
    return GameResources(
      base,
      store,
      await Desk.read(active ?? base, store),
      repo,
      failed,
    );
  }
}

final class Desk {
  Desk._(
    this.pack,
    this.saved,
    this.stats,
    this.pending,
    this.sound,
    this.fast,
  );

  final KPack pack;
  final List<Deck> saved;
  final Statistics stats;
  final bool pending, sound, fast;

  late final List<Deck> starters = List.unmodifiable([
    for (final id in pack.rules.factions.keys)
      Deck.starter(pack.rules, id, pack.name(id)),
  ]);

  List<Deck> get playable => [
    for (final d in [...saved, ...starters])
      if (d.inspect(pack.rules).isEmpty) d,
  ];

  static Future<Desk> read(KPack pack, LocalStore store) async {
    final vault = BattleVault(store, pack);
    Future<T> or<T>(Future<T> Function() read, T fallback) async {
      try {
        return await read();
      } catch (_) {
        return fallback;
      }
    }

    final decks = await or<List<Deck>>(
      DeckLibrary(store, pack.id, pack.rules).load,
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
    return Desk._(pack, List.unmodifiable(decks), stats, pending, sound, fast);
  }
}

final class DeskController extends Notifier<Desk> {
  @override
  Desk build() => ref.watch(resourcesProvider).initial;

  LocalStore get _store => ref.read(resourcesProvider).store;
  DeckLibrary get _decks =>
      DeckLibrary(_store, state.pack.id, state.pack.rules);
  BattleVault get _vault => BattleVault(_store, state.pack);

  Future<void> refresh({KPack? pack}) async {
    final next = await Desk.read(pack ?? state.pack, _store);
    if (ref.mounted) state = next;
  }

  Future<void> activate(KPack? pack) async {
    final resources = ref.read(resourcesProvider);
    await resources.repository.save(pack);
    if (ref.mounted) await refresh(pack: pack ?? resources.base);
  }

  Future<void> settings({bool? sound, bool? fast}) async {
    if (sound != null) await _store.put('sound', sound ? 'on' : 'off');
    if (fast != null) await _store.put('fast', fast ? 'on' : 'off');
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
    final log = code.trim().startsWith('{')
        ? MatchLog.fromJson(jsonDecode(code) as Map<String, Object?>)
        : MatchLog.decode(code);
    final replay = ReplayTimeline.verify(state.pack, log);
    if (replay.winner == null) throw const FormatException('Incomplete replay');
    return replay;
  }
}
