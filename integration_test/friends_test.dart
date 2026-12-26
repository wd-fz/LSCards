import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/main.dart';
import 'package:lscards/network/lan.dart';
import 'package:lscards/network/room_client.dart';
import 'package:lscards/network/room_protocol.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/friend_vault.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/art.dart';
import 'package:material_ui/material_ui.dart';

// Exercise the native app's actual listener and lobby, including room disposal.
// No system preferences or Cloudflare account are required for this test.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native UI hosts a discoverable room, reconnects and rematches', (
    t,
  ) async {
    final bytes = await rootBundle.load('assets/harbor.kpack');
    final pack = KPack.decode(Uint8List.sublistView(bytes));
    await Shaders.load();
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    final data = await GameResources.load(pack, store);
    await t.pumpWidget(
      ProviderScope(
        overrides: [resourcesProvider.overrideWithValue(data)],
        child: const LSCards(),
      ),
    );
    await t.pumpAndSettle();
    Finder key(String id) => find.byKey(ValueKey(id));
    Future<void> until(bool Function() done, String step) async {
      final clock = Stopwatch()..start();
      while (!done()) {
        if (clock.elapsed > const Duration(seconds: 30)) {
          fail('Timed out during $step');
        }
        await t.pump(const Duration(milliseconds: 80));
      }
    }

    Future<void> press(Finder button) async {
      await until(() => button.evaluate().isNotEmpty, button.toString());
      await t.ensureVisible(button.first);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(button.first);
      await t.pump(const Duration(milliseconds: 450));
    }

    await press(key('home-room.title'));
    await press(key('choice-true'));
    await press(key('friend-create'));
    final invitationText = key('friend-invitation');
    await until(() => invitationText.evaluate().isNotEmpty, 'create');
    final code = invitation(t.widget<Text>(invitationText).data!);
    final listing = (await discoverRooms()).singleWhere((r) => r.code == code);
    expect(listing.rules, pack.rulesHash);
    final vault = FriendVault(MemoryStore(), pack);
    RoomClient visitor(RoomTicket ticket, Admission op) {
      final guest = RoomClient(pack, vault, ticket, op);
      addTearDown(guest.close);
      unawaited(guest.connect());
      return guest;
    }

    var guest = visitor(
      RoomTicket.fresh(code, address: listing.address),
      Admission.join,
    );
    await until(() => guest.status == RoomStatus.lobby, 'join');
    guest.setReady(Deck.starter(pack.rules, 'ridge', '远山'));
    await press(key('friend-ready'));
    await until(
      () => guest.ready.values.whereType<String>().length == 2,
      'ready',
    );
    await press(key('friend-start'));
    await until(() => guest.live, 'start');
    for (var i = 0; i < 2; i++) {
      if (guest.session!.canInput) {
        expect((await guest.session!.submit(Mulligan())).accepted, isTrue);
      } else {
        final keep = key('mulligan-go');
        await until(
          () =>
              keep.evaluate().isNotEmpty &&
              t.widget<FilledButton>(keep).onPressed != null,
          'own mulligan',
        );
        await press(keep);
      }
      await until(() => guest.sequence == i + 1, 'mulligan echo');
    }
    final position = guest.stateHash;
    final board = find.byType(BattleScreen);
    await guest.close();
    await until(() => !t.widget<BattleScreen>(board).connected, 'disconnected');
    guest = visitor((await vault.tickets()).single, Admission.resume);
    await until(
      () => guest.live && t.widget<BattleScreen>(board).connected,
      'resume',
    );
    expect(guest.stateHash, position);
    expect(guest.sequence, 2);
    // The peer can resign while a modal covers our table.
    await press(key('battle-menu'));
    expect(key('battle-continue'), findsOneWidget);
    expect((await guest.session!.submit(const Resign())).accepted, isTrue);
    final again = key('friend-rematch');
    await until(() => again.evaluate().isNotEmpty, 'result');
    expect(find.text('胜利'), findsOneWidget);
    expect(find.byType(BattleScreen), findsNothing);
    expect(invitation(t.widget<Text>(invitationText).data!), code);
    expect(key('battle-continue'), findsNothing);
    await press(find.text('战报'));
    await press(find.text('关闭'));
    await press(key('result-report'));
    await press(find.byTooltip('关闭'));
    final lastFaction = guest.session!.view!.opponent.faction;
    await press(again);
    await until(() => guest.votes.contains(Side.a), 'first invite');
    expect(guest.ready[Side.a], lastFaction);
    await press(key('friend-deck'));
    await until(
      () => guest.votes.isEmpty,
      'changing decks cancels the invitation',
    );
    await press(key('choose-deck-1'));
    guest.again(true);
    await press(again);
    await until(() => guest.round == 2 && guest.live, 'rematch');
    expect(guest.sequence, 0);
    expect(guest.session!.view!.opponent.faction, isNot(lastFaction));
    await press(key('battle-menu'));
    await press(find.text('认输'));
    await press(find.text('确认'));
    await until(() => guest.session!.finished, 'resign');
    expect(guest.session!.review().winner, Side.b);
    await press(find.text('返回联机大厅'));
    await press(key('friend-history'));
    await until(() => find.text('1 胜    1 负').evaluate().isNotEmpty, 'archive');
    expect((await vault.stats()).recent.length, 2);
    expect((await discoverRooms()).any((r) => r.code == code), isFalse);
    expect(t.takeException(), isNull);
  }, skip: !lanAvailable);
}
