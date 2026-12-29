import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'pack/kpack.dart';
import 'state/desk.dart';
import 'state/pack_shelf.dart';
import 'state/platform/shelf_memory.dart'
    if (dart.library.io) 'state/platform/shelf_io.dart'
    if (dart.library.js_interop) 'state/platform/shelf_web.dart';
import 'state/preferences.dart';
import 'state/store.dart';
import 'ui/cards/art.dart';
import 'ui/home.dart';
import 'ui/style.dart';
import 'ui/words.dart';

Future<GameResources> loadGame() async {
  final shaders = Shaders.load();
  final asset = await rootBundle.load('assets/harbor.kpack');
  final base = await compute(KPack.decode, Uint8List.sublistView(asset));
  await shaders;
  LocalStore store = Preferences();
  try {
    await store.get('sound');
  } catch (_) {
    store = MemoryStore();
  }
  return GameResources.load(
    base,
    store,
    repository: PackRepository(
      deviceShelf(),
      worker: true,
      webAssets: kIsWeb ? rootBundle : null,
      persistWebBundle: kIsWeb,
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  for (final family in ['Noto', 'Barlow']) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString('assets/fonts/OFL-$family.txt'));
    });
  }
  runApp(
    ProviderScope(
      overrides: [resourcesProvider.overrideWithValue(await loadGame())],
      child: const LSCards(),
    ),
  );
}

class LSCards extends ConsumerWidget {
  const LSCards({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(deskProvider.select((d) => d.builtIn));
    final pack = ref.watch(deskProvider.select((d) => d.pack));
    final display = ref.watch(deskProvider.select((d) => d.display));
    return MaterialApp(
      title: 'LSCards',
      theme: fieldTheme(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            disableAnimations:
                display.speed == Motion.instant ||
                (display.reduce ?? media.disableAnimations),
            textScaler: display.scale == 1
                ? media.textScaler
                : TextScaler.linear(
                    media.textScaler.scale(14) / 14 >= display.scale
                        ? media.textScaler.scale(14) / 14
                        : display.scale,
                  ),
          ),
          child: Words(pack: pack, base: base, child: child!),
        );
      },
      home: const CommandHome(),
    );
  }
}
