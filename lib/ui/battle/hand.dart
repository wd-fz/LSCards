import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../cards/battle_card.dart';
import '../cards/inspect.dart';
import '../style.dart';
import '../words.dart';
import 'selection.dart';

double handTilt(int count, int position) => (position - (count - 1) / 2) * .028;

/// The fan and the last frame of an incoming draw share this layout.
Rect handSlotRect(Size area, int count, int position, {bool raised = false}) {
  final height = math.min(204.0, area.height * .914);
  final w = math.min(
    height * BattleCardWidget.ratio,
    math.min(area.width * .54, (area.width - 24) / (1 + .55 * (count - 1))),
  );
  final step = math.min(
    w + 5.0,
    math.max(0.0, area.width - w - 22) / math.max(1, count - 1),
  );
  final offset = position - (count - 1) / 2;
  return Rect.fromLTWH(
    (area.width - w) / 2 + step * offset,
    raised ? -height * .09 : height * (.012 + .002 * offset * offset),
    w,
    w / BattleCardWidget.ratio,
  );
}

class HandFan extends StatefulWidget {
  const HandFan({
    super.key,
    required this.pack,
    required this.view,
    required this.input,
    this.director,
    this.onFocus,
    this.interactive = true,
  });
  final KPack pack;
  final PlayerView view;
  final BattleInput input;
  final AnimationDirector? director;
  final ValueChanged<int?>? onFocus;
  final bool interactive;
  @override
  State<HandFan> createState() => _HandFanState();
}

class _HandFanState extends State<HandFan> {
  int? _hover;
  Timer? _timer;
  ({int index, Offset origin})? _pending;

  void _cancelPreview() {
    _timer?.cancel();
    _timer = null;
    _pending = null;
  }

  bool _hidden(int i) =>
      widget.director?.awaitingDraw(widget.view, widget.view.handOrder[i]) ??
      false;

  void _focus(int i) {
    if (widget.input.sight.value != null ||
        i >= widget.view.handOrder.length ||
        _hidden(i) ||
        widget.input.selection?.hand == widget.view.handOrder[i]) {
      return;
    }
    setState(() => _hover = i);
    widget.onFocus?.call(widget.view.handOrder[i]);
  }

  void _track(int i, PointerEvent event) {
    if (_hover == i ||
        i >= widget.view.handOrder.length ||
        _hidden(i) ||
        widget.input.sight.value != null) {
      return;
    }
    if (!kIsWeb || event.kind != PointerDeviceKind.mouse) {
      _focus(i);
      return;
    }
    // Only expand the card under a resting mouse. Ignore slight hand jitter
    // and leave click, drag, touch and keyboard input on their usual path.
    if (event.buttons != 0 ||
        widget.input.selection?.hand == widget.view.handOrder[i]) {
      return;
    }
    if (_pending case (index: final j, origin: final anchor)
        when j == i && (event.position - anchor).distanceSquared <= 36) {
      return;
    }
    _cancelPreview();
    _pending = (index: i, origin: event.position);
    _timer = Timer(const Duration(milliseconds: 64), () {
      _cancelPreview();
      _focus(i);
    });
  }

  @override
  void didUpdateWidget(HandFan oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.view != widget.view || !widget.interactive) {
      _cancelPreview();
    }
  }

  @override
  void dispose() {
    _cancelPreview();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final director = widget.director;
    if (director == null) return _fan();
    return ListenableBuilder(
      listenable: director.handChanges,
      builder: (_, _) => _fan(),
    );
  }

  Widget _fan() {
    final hand = widget.view.handOrder;
    if (hand.isEmpty) {
      return Center(
        child: Text(
          context.tr('battle.pile', 0),
          style: const TextStyle(color: Tone.dim),
        ),
      );
    }
    final director = widget.director;
    final visible =
        director?.fanOrder(widget.view, entering: director.landing) ?? hand;
    final slots = [for (final index in hand) visible.indexOf(index)];
    final hidden = [for (var i = 0; i < hand.length; i++) _hidden(i)];
    return LayoutBuilder(
      builder: (context, c) {
        final active =
            widget.input.selection?.hand ?? widget.input.reading?.hand;
        final focus = active == null ? _hover : hand.indexOf(active);
        // Paint from both edges toward the raised card. Even a full hand
        // keeps a tappable edge on each neighbor on narrow screens.
        final peak = (focus ?? hand.length - 1).clamp(0, hand.length - 1);
        final order = [
          // Pending cards must not intercept a gesture on an existing card.
          for (var i = 0; i < hand.length; i++)
            if (hidden[i]) i,
          for (var i = 0; i < peak; i++)
            if (!hidden[i]) i,
          for (var i = hand.length - 1; i >= peak; i--)
            if (!hidden[i]) i,
        ];
        final fan = Stack(
          clipBehavior: Clip.none,
          children: [
            for (final i in order)
              _FanPosition(
                key: ValueKey(i),
                cardKey: ValueKey('hand-$i'),
                rect: handSlotRect(
                  c.biggest,
                  slots[i] < 0 ? hand.length : visible.length,
                  slots[i] < 0 ? i : slots[i],
                  raised: !hidden[i] && i == focus,
                ),
                child: MouseRegion(
                  onEnter: (e) => _track(i, e),
                  onHover: kIsWeb ? (e) => _track(i, e) : null,
                  onExit: (_) {
                    if (_pending?.index == i) _cancelPreview();
                    if (_hover == i) {
                      setState(() => _hover = null);
                      widget.onFocus?.call(null);
                    }
                  },
                  child: Transform.rotate(
                    angle:
                        hidden[i] ||
                            i == focus ||
                            MediaQuery.disableAnimationsOf(context)
                        ? 0
                        : handTilt(visible.length, slots[i]),
                    child: _card(i, hand[i], hidden[i]),
                  ),
                ),
              ),
          ],
        );
        if (!kIsWeb) return fan;
        return Listener(onPointerDown: (_) => _cancelPreview(), child: fan);
      },
    );
  }

  Widget _card(int position, int i, bool hidden) {
    final source = Selection.hand(i);
    final v = widget.view, pack = widget.pack, input = widget.input;
    final id = v.handCard(i);
    final reserved = v.reserved(i);
    final selected = source.same(input.selection) || source.same(input.reading);
    final face = hidden
        ? const SizedBox.expand()
        : BattleCardWidget(
            pack: pack,
            card: pack.rules[id],
            known: v.me.revealed.containsKey(position),
            reserved: reserved,
            morale: v.homeImmune ? 0 : v.moraleCost(pack.rules[id]),
            resistance: resistanceEntry(
              v.pieces,
              v.side,
              pack.rules[id],
              rules: pack.rules,
            ),
            mountain: mountainBonus(
              pack.rules,
              v.pieces,
              v.side,
              pack.rules[id],
            ),
            available:
                widget.interactive && !reserved && source.options(v).isNotEmpty,
            selected: selected,
            tilt: widget.interactive,
            hoverTilt: !kIsWeb || _hover == position,
          );
    final sourceCard = PickSource(
      pack: pack,
      source: source,
      input: input,
      view: v,
      id: id,
      enabled: widget.interactive,
      onTap: () => input.read(source),
      child: face,
    );
    if (widget.director == null) return sourceCard;
    // The action is committed already. Hide the duplicate face until it
    // lands, but keep its gesture recognizer mounted so the very first
    // pointer down can skip the animation and drag this card immediately.
    return Opacity(
      key: ValueKey('arrival-$position'),
      opacity: hidden ? 0 : 1,
      child: sourceCard,
    );
  }
}

class OpeningHand extends StatefulWidget {
  const OpeningHand({
    super.key,
    required this.pack,
    required this.view,
    required this.submit,
    required this.enlarge,
    this.simultaneous = false,
    required this.confirmed,
    required this.busy,
  });
  final KPack pack;
  final PlayerView view;
  final void Function(Mulligan) submit;
  final ValueChanged<String> enlarge;
  final bool simultaneous;
  final bool confirmed;
  final bool busy;
  @override
  State<OpeningHand> createState() => OpeningHandState();
}

class OpeningHandState extends State<OpeningHand> {
  final _replaced = <int>{};

  void confirm() {
    if (widget.busy || widget.confirmed) return;
    final choice = Mulligan(_replaced);
    if (widget.view.allowsOpening(choice)) widget.submit(choice);
  }

  void toggle(int i) {
    if (!mounted || widget.busy) return;
    setState(() {
      if (!_replaced.add(i)) _replaced.remove(i);
    });
  }

  Widget _startingCard(int i, String id, double height) {
    final marked = _replaced.contains(i);
    final label = context.tr(marked ? 'mulligan.keep' : 'mulligan.swap');
    final width = height * BattleCardWidget.ratio;
    void details() => inspectCard(
      context,
      widget.pack,
      id,
      actions: (c) => FilledButton(
        key: ValueKey('inspect-toggle-$i'),
        onPressed: widget.busy
            ? null
            : () {
                Navigator.pop(c);
                toggle(i);
              },
        child: Text(label),
      ),
    );
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: ValueKey('mulligan-$i'),
            onTap: widget.busy ? null : () => toggle(i),
            onLongPress: () => widget.enlarge(id),
            onSecondaryTap: () => widget.enlarge(id),
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  BattleCardWidget(
                    pack: widget.pack,
                    card: widget.pack.rules[id],
                    selected: marked,
                  ),
                  if (marked)
                    ColoredBox(
                      color: Colors.black26,
                      child: Icon(
                        Icons.sync,
                        size: math.min(46, width * .5),
                        color: Tone.gold,
                        semanticLabel: context.tr('mulligan.flag'),
                      ),
                    ),
                  Positioned(
                    right: width * .035,
                    top: height * .16,
                    child: SizedBox.square(
                      dimension: math.min(40, width * .44),
                      child: IconButton.filledTonal(
                        key: ValueKey('mulligan-zoom-$i'),
                        style: IconButton.styleFrom(
                          foregroundColor: Tone.paper,
                          backgroundColor: Colors.black87,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: details,
                        tooltip: context.tr('battle.inspectCard'),
                        icon: const Icon(Icons.zoom_in, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 36,
            child: OutlinedButton(
              key: ValueKey('mulligan-toggle-$i'),
              style: OutlinedButton.styleFrom(
                foregroundColor: marked ? Tone.gold : Tone.paper,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                minimumSize: const Size(70, 36),
              ),
              onPressed: widget.busy ? null : () => toggle(i),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.view;
    if (widget.confirmed) {
      return Center(
        key: const ValueKey('opening-confirmed'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle_outline, color: Tone.gold, size: 46),
            const SizedBox(height: 14),
            Text(context.tr('ui.confirmed'), style: heading(23)),
            const SizedBox(height: 10),
            Text(
              context.tr('ui.awaitBoth'),
              style: const TextStyle(color: Tone.secondary),
            ),
          ],
        ),
      );
    }
    final count = v.hand.length;
    return LayoutBuilder(
      builder: (context, c) {
        final compact = c.maxHeight < 420;
        final columns = c.maxWidth < 550 && c.maxHeight > 450
            ? (count == 4 ? 2 : 3)
            : count;
        final rows = (count / columns).ceil();
        final height = math
            .min(
              294.0,
              math.min(
                (c.maxHeight - (compact ? 83 : 153) - 52 * rows) / rows,
                (c.maxWidth - 26 - 10 * columns) /
                    columns /
                    BattleCardWidget.ratio,
              ),
            )
            .clamp(50.0, 294.0)
            .toDouble();
        final allowed = v.allowsOpening(Mulligan(_replaced));
        return Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compact) ...[
                  Text(context.tr('phase.mulligan'), style: heading(26)),
                  const SizedBox(height: 6),
                ],
                Text(
                  context.tr(
                    widget.simultaneous ? 'ui.openingHelp' : 'mulligan.help',
                  ),
                  style: const TextStyle(color: Tone.secondary),
                ),
                SizedBox(height: compact ? 9 : 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 12,
                  children: [
                    for (final (i, id) in v.hand.indexed)
                      _startingCard(i, id, height),
                  ],
                ),
                SizedBox(height: compact ? 9 : 22),
                FilledButton.icon(
                  key: const ValueKey('mulligan-go'),
                  onPressed: widget.busy || !allowed ? null : confirm,
                  icon: Icon(_replaced.isEmpty ? Icons.done_all : Icons.sync),
                  label: Text(
                    context.tr(
                      _replaced.isEmpty ? 'keep' : 'swap',
                      _replaced.length,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Interpolate the same fan rectangles using the paint transform on web.
/// A moving hand no longer forces a new Stack layout for every animation
/// tick. The child receives the transformed hit tests and semantics.
class _FanPosition extends StatelessWidget {
  const _FanPosition({
    required super.key,
    required this.rect,
    required this.cardKey,
    required this.child,
  });
  final Rect rect;
  final Key cardKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 135);
    final body = KeyedSubtree(key: cardKey, child: child);
    if (!kIsWeb || rect.isEmpty) {
      return AnimatedPositioned.fromRect(
        rect: rect,
        duration: duration,
        curve: Curves.easeOut,
        child: body,
      );
    }
    return Positioned(
      left: 0,
      top: 0,
      width: rect.width,
      height: rect.height,
      child: TweenAnimationBuilder<Rect?>(
        duration: duration,
        curve: Curves.easeOut,
        tween: RectTween(begin: rect, end: rect),
        child: body,
        builder: (_, value, child) {
          final at = value!;
          return Transform(
            transform: Matrix4.identity()
              ..translateByDouble(at.left, at.top, 0, 1)
              ..scaleByDouble(
                at.width / rect.width,
                at.height / rect.height,
                1,
                1,
              ),
            child: child,
          );
        },
      ),
    );
  }
}
