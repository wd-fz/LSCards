import 'package:flutter/widgets.dart';

import '../pack/kpack.dart';

/// The built-in pack provides missing interface strings when a creator only
/// supplies their own card and faction names.
final class Words extends InheritedWidget {
  const Words({
    super.key,
    required this.pack,
    required this.base,
    required super.child,
  });
  final KPack pack, base;

  static Words of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Words>()!;

  @override
  bool updateShouldNotify(Words oldWidget) =>
      oldWidget.pack != pack || oldWidget.base != base;
}

final _parameter = RegExp(r'\{([012])\}');

// These instructions describe the controls and rules of the running app.
// Older .kpack files still contain labels for the former click-to-play UI.
const _hostLabels = {
  'editor',
  'noDeck',
  'mulligan.help',
  'mulligan.swap',
  'mulligan.keep',
  'mulligan.flag',
  'battle.hint',
  'battle.inspect',
  'battle.deploy',
  'battle.dropOrder',
  'battle.move',
  'deck.invalid',
  'battle.dragTarget',
  'deck.importAllyElite',
  'deck.empty',
  'deck.rules',
  'deck.issue.allyElite',
  'deck.noAllyElites',
  'lint.rarity.allyElite',
  'help.intro',
  'help.counter',
  'help.battleBody',
  'help.deckBody',
  'help.link',
  'help.suppress',
  'draft.note',
  'editor.artTip',
  'editor.saved',
  'editor.discardInfo',
  'editor.exportPack',
  'editor.packBad',
  'editor.packFail',
  'editor.restoreFailed',
  'editor.menu',
  'editor.deleteCard',
  'editor.importedBase',
  'training.intro',
  'training.units',
  'training.breakout.hint',
  'training.pair.hint',
};

extension Translate on BuildContext {
  String tr(String key, [Object? a, Object? b, Object? c]) {
    final words = Words.of(this);
    final host =
        key.startsWith('ui.') ||
        key.startsWith('mod.') ||
        key.startsWith('room.') ||
        _hostLabels.contains(key);
    final text =
        (host ? words.base.lookup(key) : null) ??
        words.pack.lookup(key) ??
        words.base.lookup(key) ??
        key;
    if (!text.contains('{')) return text;
    return text.replaceAllMapped(
      _parameter,
      (m) => [a, b, c][int.parse(m[1]!)].toString(),
    );
  }
}
