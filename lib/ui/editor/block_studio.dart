import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/block_catalog.dart';
import '../../pack/kpack.dart';
import '../../pack/script_help.dart';
import '../style.dart';
import '../words.dart';

part 'block_canvas.dart';
part 'block_inspector.dart';
part 'block_controls.dart';
part 'block_palette.dart';
part 'block_forms.dart';

class BlockStudio extends StatefulWidget {
  const BlockStudio({
    super.key,
    required this.doc,
    required this.book,
    required this.pack,
    required this.kind,
    required this.initialOffset,
    required this.issue,
    required this.change,
    required this.files,
    required this.undo,
    required this.redo,
  });
  final ScriptBlocks doc;
  final RuleBook book;
  final KPack pack;
  final CardKind? kind;
  final int initialOffset;
  final ScriptProblem? issue;
  final void Function(ScriptBlocks, int) change;
  final Widget files;
  final VoidCallback? undo, redo;

  @override
  BlockStudioState createState() => BlockStudioState();
}

class BlockStudioState extends State<BlockStudio> {
  void _refresh(VoidCallback action) => setState(action);
  ScriptBlocks get doc => widget.doc;
  BlockCatalog? _catalog;
  BlockCatalog get catalog => _catalog ??= BlockCatalog(
    doc: doc,
    book: widget.book,
    kind: widget.kind,
    translate: context.tr,
    cardName: widget.pack.name,
  );
  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  final _anchors = <ScriptBlock, GlobalKey>{};
  final _closed = <ScriptBlock>{};
  final _pages = <(ScriptBlock, BlockPart), int>{};
  static const _pageSize = 36;
  int? get selectedOffset =>
      _selected == null ? null : doc.span(_selected!).start;
  void _showPath(ScriptBlocks tree, ScriptBlock b) {
    var slot = tree.location(b);
    while (slot != null) {
      _closed.remove(slot.parent);
      if (!slot.input && slot.siblings.length > _pageSize) {
        _pages[(slot.parent, slot.part)] = slot.index ~/ _pageSize;
      }
      slot = tree.location(slot.parent);
    }
  }

  ScriptBlock? _selected, _clipboard;
  BlockSlot? _cursor;
  bool _dragging = false;
  bool _headers = false;
  bool _values = false;
  double _zoom = 1;
  ScriptBlocks? _expected;
  bool _inspect = true;
  ScriptBlock? _problem;
  late double _minimumWidth;
  void _measure() {
    final large = <ScriptBlock, double>{doc.root: 0};
    _minimumWidth = 289;
    for (final b in doc.root.walk.skip(1)) {
      final parent = doc.location(b)!.parent;
      final inset = (large[parent] ?? 0) + (b.kind.expression ? 30 : 26);
      large[b] = inset;
      _minimumWidth = math.max(_minimumWidth, 199 + inset);
    }
  }

  BlockSlot get _end =>
      BlockSlot(doc.root, BlockPart.body, doc.declarations.length);
  BlockSlot get _slot => _headers ? _end : _cursor ?? _end;
  GlobalKey _anchor(ScriptBlock b) => _anchors.putIfAbsent(b, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _measure();
    _open(widget.initialOffset);
  }

  void _open(int offset) {
    _cursor = null;
    _selected = null;
    _closed.clear();
    _pages.clear();
    final large = doc.root.walk.take(150).length >= 150;
    if (large) {
      for (final b in doc.root.walk) {
        if (b.kind.container && b != doc.root && b.body.isNotEmpty) {
          _closed.add(b);
        }
      }
    }
    final block = doc.at(offset) ?? doc.declarations.firstOrNull;
    if (block != null) {
      _choose(block);
      if (offset > 0) _reveal(block);
    }
  }

  @override
  void didUpdateWidget(BlockStudio oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.doc != oldWidget.doc ||
        widget.book != oldWidget.book ||
        widget.kind != oldWidget.kind ||
        widget.pack != oldWidget.pack) {
      _catalog = null;
    }
    if (widget.doc != oldWidget.doc) {
      _measure();
      _anchors.removeWhere((b, _) => !doc.contains(b));
      _closed.removeWhere((b) => !doc.contains(b));
      _pages.removeWhere((key, _) => !doc.contains(key.$1));
      if (doc != _expected) _open(widget.initialOffset);
      _expected = null;
    }
  }

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _choose(ScriptBlock? block, {BlockSlot? at}) {
    _selected = block;
    if (block == null || !block.kind.expression) _values = false;
    if (block != null) _showPath(doc, block);
    final item = block == null ? null : _statement(doc, block);
    _cursor = at ?? (item == null ? _end : _next(doc, item));
    _headers = false;
  }

  ScriptBlock _statement(ScriptBlocks tree, ScriptBlock block) =>
      !block.kind.expression
      ? block
      : tree.ancestors(block).firstWhere((b) => !b.kind.expression);

  BlockSlot _next(ScriptBlocks tree, ScriptBlock block) {
    if (block.kind.container) {
      final i = block.body.indexWhere(
        (b) => const {
          BlockKind.next,
          BlockKind.stop,
          BlockKind.result,
        }.contains(b.kind),
      );
      return BlockSlot(block, BlockPart.body, i < 0 ? block.body.length : i);
    }
    return tree.location(block)!.after;
  }

  void _reveal(ScriptBlock block) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _anchors[block]?.currentContext;
      if (context != null) Scrollable.ensureVisible(context, alignment: .28);
    });
  }

  void locate(int offset) {
    final b = doc.at(offset) ?? doc.declarations.lastOrNull;
    if (b == null) return;
    setState(() => _choose(b));
    _reveal(b);
  }

  void _edit(ScriptBlocks Function() make, {ScriptBlock? focus, int? near}) {
    try {
      final next = make();
      final pos = near ?? (_selected == null ? 0 : doc.span(_selected!).start);
      final item = focus != null && next.contains(focus)
          ? focus
          : next.at(pos) ?? next.declarations.lastOrNull;
      _expected = next;
      _selected = item;
      if (item == null || !item.kind.expression) _values = false;
      _cursor = item == null ? null : _next(next, _statement(next, item));
      _headers = false;
      if (item != null) {
        _showPath(next, item);
        _reveal(item);
      }
      widget.change(next, item == null ? 0 : next.span(item).start);
    } on ScriptProblem catch (e) {
      notice(context, e.message);
    }
  }

  void _replace(ScriptBlock b, ScriptBlock next) =>
      _edit(() => doc.replace(b, next), focus: next);
  void _insert(BlockSlot gap, ScriptBlock b) => _edit(
    () => doc.change(slot: gap, insert: b),
    focus: b,
  );

  void _drag(bool active) {
    if (mounted && _dragging != active) setState(() => _dragging = active);
  }

  // A palette item denotes an operation, not an old expression tree. Resolve
  // it in the recipient's scope so a wrapper keeps the destination's value
  // and can never splice references from an unrelated branch into the tree.
  ScriptBlock? _forSlot(BlockSlot slot, String id) {
    if (slot.input && slot.parent.kind == BlockKind.evaluate) return null;
    final choices = slot.input
        ? catalog.values(slot)
        : slot.top
        ? catalog.headers()
        : catalog.statements(slot);
    for (final c in choices) {
      if (c.id == id) return c.block;
    }
    return null;
  }

  void _drop(BlockSlot slot, _Cargo payload) {
    _drag(false);
    final b = payload.block;
    if (payload.choice case final id?) {
      final target = _forSlot(slot, id);
      if (target == null) return;
      if (slot.input) {
        _replace(slot.siblings[slot.index], target);
      } else {
        _pick(slot, target);
      }
    } else if (slot.input) {
      _edit(() => doc.swap(b, slot.siblings[slot.index]), focus: b);
    } else {
      _edit(() => doc.move(b, slot), focus: b);
    }
  }

  bool _canDrop(BlockSlot slot, _Cargo item) {
    final b = item.block;
    if (!slot.accepts(b)) return false;
    if (item.choice case final id?) return _forSlot(slot, id) != null;
    if (!doc.contains(b) ||
        slot.parent == b ||
        doc.ancestors(slot.parent).contains(b)) {
      return false;
    }
    if (!slot.input) return true;
    final old = slot.siblings[slot.index];
    final other = doc.location(b);
    if (b == old ||
        other == null ||
        !other.input ||
        doc.ancestors(b).contains(old)) {
      return false;
    }
    bool fits(BlockSlot into, ScriptBlock value) =>
        (doc.reference(into) == null || value.kind == BlockKind.text) &&
        (into.parent.kind == BlockKind.evaluate
            ? value.kind == BlockKind.call
            : doc.expected(into).accepts(doc.output(value)));
    return fits(slot, b) && fits(other, old);
  }

  Future<void> findBlock() async {
    final blocks = doc.root.walk.skip(1).toList();
    final b = await _modal<ScriptBlock>(
      context,
      '查找积木',
      _Locator(doc: doc, blocks: blocks, label: _title),
    );
    if (mounted && b != null && doc.contains(b)) locate(doc.span(b).start);
  }

  @override
  Widget build(BuildContext context) {
    _problem = widget.issue == null ? null : doc.at(widget.issue!.offset);
    return Focus(
      onKeyEvent: _key,
      autofocus: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 818 && box.maxHeight >= 325;
          final short = box.maxHeight < 290;
          final canInspect = box.maxWidth >= 1160 && box.maxHeight >= 385;
          return Row(
            children: [
              if (wide) ...[
                SizedBox(
                  width: box.maxWidth >= 1200 ? 278 : 244,
                  child: _library(),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (box.maxHeight >= 118) _tools(wide, short, canInspect),
                    Expanded(child: _canvas()),
                    if (_selected != null && box.maxHeight >= 165)
                      _actions(_selected!),
                  ],
                ),
              ),
              if (canInspect && _inspect) ...[
                const VerticalDivider(width: 1),
                SizedBox(
                  width: (box.maxWidth * .24).clamp(277, 420),
                  child: _BlockInspector(
                    doc: doc,
                    selection: _selected,
                    title: _selected == null ? '积木与代码' : _title(_selected!),
                    locate: locate,
                    close: () => setState(() => _inspect = false),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

typedef _Cargo = ({ScriptBlock block, String? choice});
