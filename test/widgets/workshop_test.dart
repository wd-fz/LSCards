import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/store.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('new compound card, linter, drag, trial, export and import', (
    t,
  ) async {
    final disk = Exchange();
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    final data = await GameResources.load(base, store);
    await mount(t, null, data: data, files: disk);
    await workshopFlow(t, disk, screenshot: capture);
    await back(t);
    expect(find.textContaining('副本 2'), findsOneWidget);
    final recovered = await GameResources.load(
      base,
      store,
      repository: data.repository,
    );
    expect(recovered.initial.pack.name('custom.1'), '海峡联络队');
  });
}
