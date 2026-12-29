import 'package:flutter/widgets.dart';

import '../../core/core.dart';
import '../../state/animation_director.dart';
import 'battle_effects.dart';
import 'fx_surface.dart';
import 'stage_stub.dart' if (dart.library.js_interop) 'stage_web.dart';

typedef CardPose = ({Rect rect, double scale});
typedef BannerPose = ({Offset offset, Matrix4 matrix, double opacity});
typedef StageBuilder = Widget Function(BuildContext, BattleStage?);

/// The live board owns the hit tests and the keys. The optional surface only
/// borrows its visible pixels, so it cannot publish hidden information.
abstract class BattleStage implements BattlePlayback {
  bool get active;
  void scene({
    required bool ahead,
    required BattleEffects effects,
    required void Function(FxSurface) markings,
    required List<Piece> pieces,
    required CardPose Function(Piece, double) pose,
    required Offset Function(double) shake,
    required Offset Function(double)? label,
  });
  Widget plate(Object id, Widget child, {Object? signature});
  Widget standby(Widget child);
  Widget banner(Widget child, BannerPose Function(double) pose);
  void prime({required bool idle});
  void detach();
  void close();
}

enum Plate { formation, field, label, art, badges, banner, resting, damage }

class StageHost extends StatefulWidget {
  const StageHost({super.key, required this.director, required this.builder});
  final AnimationDirector director;
  final StageBuilder builder;

  @override
  State<StageHost> createState() => _StageHostState();
}

class _StageHostState extends State<StageHost> {
  final _stage = createStage();
  void _detach(AnimationDirector d) {
    if (d.playback == _stage) d.playback = null;
    _stage?.detach();
  }

  @override
  void didUpdateWidget(StageHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.director != oldWidget.director) _detach(oldWidget.director);
  }

  @override
  void dispose() {
    _detach(widget.director);
    _stage?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = _stage;
    if (stage != null) {
      final visible =
          (ModalRoute.isCurrentOf(context) ?? true) &&
          TickerMode.valuesOf(context).enabled &&
          !MediaQuery.disableAnimationsOf(context);
      if (visible) {
        widget.director.playback = stage;
      } else {
        _detach(widget.director);
      }
    }
    return widget.builder(context, stage);
  }
}
