import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lscards/main.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/platform/shelf_io.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/workshop_files.dart';
import 'package:lscards/ui/cards/art.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/workshop_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('workshop to sandbox to exported and restored pack', (t) async {
    final bytes = await rootBundle.load('assets/harbor.kpack');
    final base = KPack.decode(Uint8List.sublistView(bytes));
    await Shaders.load();
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    // On a fresh macOS sandbox the cache directory may not exist yet.
    final cache = await getTemporaryDirectory();
    await cache.create(recursive: true);
    final temp = await cache.createTemp('lscards-it-');
    addTearDown(() => temp.delete(recursive: true));
    final repository = PackRepository(
      NativeShelf(() async => temp),
      worker: true,
    );
    final data = await GameResources.load(base, store, repository: repository);
    final disk = Exchange();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          resourcesProvider.overrideWithValue(data),
          workshopFilesProvider.overrideWithValue(disk),
        ],
        child: const LSCards(),
      ),
    );
    await t.pumpAndSettle();
    await workshopFlow(t, disk);
    final reopened = await GameResources.load(
      base,
      store,
      repository: repository,
    );
    expect(reopened.restoreFailed, isFalse);
    expect(reopened.initial.pack.rulesHash, currentPack(t).rulesHash);
    expect(reopened.initial.pack.name('custom.1'), '海峡联络队');
  });
}
