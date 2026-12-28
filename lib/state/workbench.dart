import '../core/core.dart';
import '../pack/card_draft.dart';
import '../pack/kpack.dart';

/// Bounded undo history of immutable drafts. Consecutive typing and camera
/// motion are coalesced, while individual changes to the rules tree are not.
final class Workbench {
  Workbench.open(this.pack, String id)
    : source = id,
      current = CardDraft.load(pack, id) {
    _saved = current;
  }
  Workbench.newCard(this.pack, this.current) : source = null;

  final KPack pack;
  final String? source;
  CardDraft current;
  CardDraft? _saved;
  final List<CardDraft> _past = [], _future = [];
  String? _group;
  bool get dirty => current != _saved;
  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;
  String get id => current.card.id;
  // RuleBook and CardDef are immutable. A camera movement, an image upload or
  // a change between two valid titles does not change any rule diagnostics.
  (CardDef, List<ScriptKeyword>?, bool, bool)? _checked;
  late List<Diagnostic> _issues;
  List<Diagnostic> get diagnostics {
    final key = (
      current.card,
      current.definitions,
      current.invalidTitle,
      current.invalidDescription,
    );
    if (key != _checked) {
      _issues = List.unmodifiable(current.inspect(pack, replacing: source));
      _checked = key;
    }
    return _issues;
  }

  void change(CardDraft next) {
    final group = next.title != current.title
        ? 'name'
        : next.text != current.text && next.automatic == current.automatic
        ? 'text'
        : next.card.id != current.card.id
        ? 'id'
        : next.look != current.look &&
              identical(current.image, next.image) &&
              next.look.art == current.look.art &&
              next.look.index == current.look.index &&
              next.look.columns == current.look.columns &&
              next.look.rows == current.look.rows &&
              next.look.foil == current.look.foil
        ? 'camera'
        : null;
    if (_group != group || group == null) {
      _past.add(current);
      if (_past.length > 64) _past.removeAt(0);
    }
    _group = group;
    _future.clear();
    current = next;
    // A sequence of new uploads should not pin every large image in memory.
    final images = <Object>{};
    var bytes = 0;
    for (var i = _past.length - 1; i >= 0; i--) {
      final image = _past[i].image;
      if (image != null && images.add(image)) bytes += image.length;
      if (bytes > 24 * 1024 * 1024) {
        _past.removeRange(0, i + 1);
        break;
      }
    }
  }

  void undo() {
    if (!canUndo) return;
    _future.add(current);
    current = _past.removeLast();
    _group = null;
  }

  void redo() {
    if (!canRedo) return;
    _past.add(current);
    current = _future.removeLast();
    _group = null;
  }

  KPack apply(String description) {
    if (diagnostics.any((d) => d.isError)) {
      throw const FormatException('Invalid draft');
    }
    return current.apply(pack, description);
  }

  CardDraft duplicate(String title) {
    final def = current.card;
    // A faction can only have one designated headquarters.
    if (def.kind == CardKind.headquarters) {
      throw const FormatException('Cannot duplicate a headquarters');
    }
    return current.withId(CardDraft.freeId(pack)).copyWith(title: title);
  }
}
