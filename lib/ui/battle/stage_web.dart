import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/scheduler.dart';
import 'package:web/web.dart' as web;

import '../../core/core.dart';
import '../../state/battle_cue.dart';
import '../../state/animation_director.dart';
import 'battle_effects.dart';
import 'dissolve_pixels.dart';
import 'fx_canvas_web.dart';
import 'stage.dart';
import 'fx_surface.dart';

part 'stage_atlas.dart';
part 'stage_burn.dart';
part 'stage_banner.dart';

BattleStage? createStage() {
  try {
    if (web.document.body == null) return null;
    return _WebStage();
  } catch (_) {
    return null;
  }
}

/// The desktop and mobile web renderers both present a whole Flutter surface
/// on repaint. Hand the changing board to one pointer-transparent canvas,
/// leaving the real controls live and the rest of the surface undisturbed.
/// Never read the browser window, a Flutter engine DOM node or a private pile.
class _WebStage implements BattleStage {
  final _element = web.HTMLCanvasElement();
  late final _ctx = _context(_element);
  late final _fx = BrowserFx(_ctx);
  final _keys = <Object, GlobalKey>{};
  final _parts = <Object, ({Object signature, Widget widget})>{};
  final _map = web.HTMLImageElement()..src = 'assets/assets/field-map.webp';
  _Atlas? _cache;
  Future<void>? _warming;
  Timer? _idle;

  @override
  void prime({required bool idle}) {
    if (!idle || active || _closed) {
      _idle?.cancel();
      _idle = null;
      return;
    }
    if (_warming == null) {
      _idle ??= Timer(const Duration(milliseconds: 175), _precache);
    }
  }

  Future<void> _precache() async {
    _idle = null;
    if (_closed || active || _warming != null) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.transientCallbackCount != 0 ||
        scheduler.schedulerPhase != SchedulerPhase.idle ||
        scheduler.hasScheduledFrame) {
      // Leave an actual gap for input. A rejected low-priority scheduler
      // task can otherwise resubmit itself continuously between two frames.
      prime(idle: true);
      return;
    }
    try {
      _prune();
      final field = _keys[Plate.field]?.currentContext;
      if (field == null) return;
      final ratio = View.of(field).devicePixelRatio;
      final cache = _Atlas(ratio);
      if (_cache?.ratio == ratio) cache.tiles.addAll(_cache!.tiles);
      await (_warming = cache.update(_keys));
      if (!_closed) _cache = cache;
    } catch (_) {
      _cache = null;
    } finally {
      _warming = null;
    }
  }

  Completer<bool>? _pending;
  int? _handle;
  _Frame? _frame, _follow;
  web.HTMLCanvasElement? _ground;
  final _baked = <int>{};
  final _viewport = GlobalKey();
  BannerPose Function(double)? _motion;
  _Spotlight? _banner;
  _PlateLayer? _occluded;
  Object? _retiring;
  VoidCallback? _tryWarm;
  void _recorded() => _tryWarm?.call();

  @override
  Widget standby(Widget child) => ExcludeSemantics(
    child: IgnorePointer(child: _SourceOnly(child: child)),
  );

  @override
  Widget banner(Widget child, BannerPose Function(double) pose) {
    _motion = pose;
    return SizedBox.expand(
      key: _viewport,
      child: Center(child: _SourceOnly(child: plate(Plate.banner, child))),
    );
  }

  bool _closed = false;
  @override
  bool get active => _pending != null;

  _WebStage() {
    _element
      ..setAttribute('aria-hidden', 'true')
      ..className = 'lscards-battle';
    _element.style
      ..position = 'fixed'
      ..pointerEvents = 'none'
      ..zIndex = '2147483644'
      ..display = 'none';
    // Negotiate the required drawing API once. If it is unavailable,
    // createStage returns null and no tile captures are scheduled.
    _ctx
      ..beginPath()
      ..roundRect(0, 0, 1, 1, 0.toJS)
      ..beginPath();
  }

  @override
  Widget plate(Object id, Widget child, {Object? signature}) {
    final previous = _parts[id];
    if (signature != null && previous?.signature == signature) {
      return previous!.widget;
    }
    if (signature == null) _parts.remove(id);
    final next = _PlateWidget(
      signature: signature,
      recorded: id == Plate.formation ? _recorded : null,
      key: _keys.putIfAbsent(id, GlobalKey.new),
      child: child,
    );
    if (signature != null) _parts[id] = (signature: signature, widget: next);
    return next;
  }

  void _prune() {
    _keys.removeWhere((id, key) => key.currentContext == null);
    _parts.removeWhere((id, _) => !_keys.containsKey(id));
  }

  @override
  void scene({
    required bool ahead,
    required BattleEffects effects,
    required void Function(FxSurface) markings,
    required List<Piece> pieces,
    required CardPose Function(Piece, double) pose,
    required Offset Function(double) shake,
    required Offset Function(double)? label,
  }) {
    final frame = _Frame(effects, pieces, pose, shake, label, markings);
    if (ahead) {
      _follow = frame;
    } else {
      _frame = frame;
    }
  }

  @override
  PlaybackPass? play(BattleCue cue, Duration duration) {
    final event = cue.event;
    if (_closed ||
        !_map.complete ||
        _map.naturalWidth == 0 ||
        switch (event.type) {
          EventType.turn ||
          EventType.morale ||
          EventType.intel ||
          EventType.credits ||
          EventType.capacity ||
          EventType.cancel => true,
          _ => false,
        }) {
      return null;
    }
    _idle?.cancel();
    _idle = null;
    _motion = null;
    final job = _pending = Completer<bool>();
    final prepared =
        _ground != null && identical(_follow?.effects.cue.event, event);
    _frame = prepared ? _follow : null;
    _follow = null;
    if (prepared) {
      unawaited(_begin(job, cue, duration, prepared: true));
    } else {
      _ground = null;
      // With a complete cache we can submit the first frame as soon as
      // Flutter records the formation. That very first scene then avoids
      // compositing the same tiles a second time under the canvas.
      var started = false;
      final cache = _cache;
      if (cache != null && _warming == null && !showCardEvent(event)) {
        _tryWarm = () {
          if (_pending != job || _frame == null) return;
          _tryWarm = null;
          try {
            final field = _keys[Plate.field]?.currentContext;
            if (field == null ||
                View.of(field).devicePixelRatio != cache.ratio) {
              return;
            }
            final atlas = _Atlas(cache.ratio)..tiles.addAll(cache.tiles);
            if (!atlas.ready(_keys)) return;
            started = true;
            unawaited(_begin(job, cue, duration, warm: atlas));
          } catch (_) {
            // A reparented layer may be between hosts until frame end.
          }
        };
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pending != job || started) return;
        _tryWarm = null;
        unawaited(_begin(job, cue, duration));
      });
      WidgetsBinding.instance.scheduleFrame();
    }
    return (shown: job.future, prepared: prepared);
  }

  Future<void> _begin(
    Completer<bool> job,
    BattleCue cue,
    Duration duration, {
    bool prepared = false,
    _Atlas? warm,
  }) async {
    try {
      final plan = _frame;
      if (plan == null || !identical(plan.effects.cue.event, cue.event)) {
        return _finish(false);
      }
      _prune();
      if (showCardEvent(cue.event) && _motion == null) return _finish(false);
      final field = _keys[Plate.field]!.currentContext!;
      final box = field.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(Offset.zero);
      final size = box.size;
      final ratio = View.of(field).devicePixelRatio;
      if (_warming != null) await _warming;
      if (_pending != job) return;
      // Cancelled captures must not overwrite a newer action's tiles.
      final atlas = warm ?? _Atlas(ratio);
      if (warm == null) {
        if (_cache?.ratio == ratio) atlas.tiles.addAll(_cache!.tiles);
        if (!prepared) await atlas.update(_keys);
      }
      if (_pending != job) return;
      final animated = [
        for (final p in plan.pieces)
          if (!_parts.containsKey(p.uid))
            (
              _keys[p.uid]!.currentContext!.findRenderObject()! as _PlateBox,
              atlas.tiles[p.uid]!.revision,
            ),
      ];
      final watched = [
        ...animated,
        if (showCardEvent(cue.event))
          (
            _keys[Plate.banner]!.currentContext!.findRenderObject()!
                as _PlateBox,
            atlas.tiles[Plate.banner]!.revision,
          ),
      ];
      _cache = atlas;
      if (!box.attached ||
          box.size != size ||
          box.localToGlobal(Offset.zero) != origin) {
        return _finish(false);
      }
      final w = (size.width * ratio).ceil(), h = (size.height * ratio).ceil();
      if (_element.width != w) _element.width = w;
      if (_element.height != h) _element.height = h;
      _ctx
        ..setTransform(ratio.toJS, 0, 0, ratio, 0, 0)
        ..lineCap = 'round';
      _element.style
        ..left = '${origin.dx}px'
        ..top = '${origin.dy}px'
        ..width = '${size.width}px'
        ..height = '${size.height}px';
      if (!_element.isConnected) web.document.body!.appendChild(_element);
      if (showCardEvent(cue.event)) {
        _banner = _Spotlight(
          _viewport.currentContext!.findRenderObject()! as RenderBox,
          atlas.tiles[Plate.banner]!,
          _motion!,
        );
      }
      final doomed = cue.lethal
          ? cue.event.target
          : cue.event.type == EventType.death
          ? cue.event.source
          : null;
      final burn =
          doomed != null &&
              atlas.has((Plate.art, doomed)) &&
              atlas.has((Plate.badges, doomed))
          ? _Dissolve(atlas, doomed)
          : null;
      late web.HTMLCanvasElement ground;
      if (prepared) {
        ground = _ground!;
        if (ground.width != w || ground.height != h || atlas.tiles.isEmpty) {
          return _finish(false);
        }
      } else {
        ground = web.HTMLCanvasElement()
          ..width = w
          ..height = h;
        final bg = _context(ground)..scale(ratio, ratio);
        final sw = _map.naturalWidth, sh = _map.naturalHeight;
        final cover = math.max(size.width / sw, size.height / sh);
        bg
          ..drawImage(
            _map,
            (size.width - sw * cover) / 2,
            (size.height - sh * cover) / 2,
            sw * cover,
            sh * cover,
          )
          ..fillStyle = 'rgba(32,38,38,0.380392)'.toJS
          ..fillRect(0, 0, size.width, size.height);
        plan.markings(BrowserFx(bg));
        for (final id in atlas.tiles.keys.whereType<String>()) {
          atlas.draw(bg, id, Offset.zero);
        }
        _baked.clear();
        if (_follow != null || _banner != null) {
          for (final p in plan.pieces) {
            if (_banner == null &&
                (p.uid == cue.event.source || p.uid == cue.event.target)) {
              continue;
            }
            _baked.add(p.uid);
            atlas.draw(bg, p.uid, plan.pose(p, 0).rect.topLeft);
          }
        }
      }
      _ground = _follow == null ? null : ground;
      num? last;
      double elapsed = 0;
      late JSFunction loop;
      void render(num _) {
        if (_pending != job) return;
        try {
          if (!box.attached ||
              box.size != size ||
              box.localToGlobal(Offset.zero) != origin ||
              View.of(field).devicePixelRatio != ratio) {
            return _finish(false);
          }
          // A live foil sweep or late illustration on a public card must
          // remain visible. Hand off to Flutter on any content change.
          for (final (box, version) in watched) {
            if (!box.attached || box.stamp.revision != version) {
              return _finish(false);
            }
          }
          final stamp = web.window.performance.now();
          final first = last == null;
          // Do not jump over the muzzle flash or the point of impact
          // when another browser task occupies an entire frame.
          final dt = stamp - (last ?? stamp);
          last = stamp;
          final ms = duration.inMicroseconds / 1000.0;
          elapsed += dt.clamp(0.0, math.max(65.0, ms / 6));
          final t = (elapsed / ms).clamp(0.0, 1.0);
          _draw(plan, atlas, size, t, burn, ground);
          _banner?.show(t);
          if (first) {
            _retiring = null;
            _element.style.display = 'block';
            // An animated foil must still be composed so that we can detect
            // its shader changes and hand playback back to the main board.
            if (animated.isEmpty && _occluded == null) {
              final layer = _keys[Plate.formation]?.currentContext
                  ?.findRenderObject();
              if (layer is _PlateBox && layer.attached) {
                _occluded = layer.stamp..covered = true;
              }
            }
          }
          if (t < 1) {
            _handle = web.window.requestAnimationFrame(loop);
          } else {
            // Present the last frame before handing off to the next cue.
            _handle = web.window.requestAnimationFrame(
              ((num _) {
                if (_pending == job) _finish(true, handoff: _follow != null);
              }).toJS,
            );
          }
        } catch (_) {
          _finish(false);
        }
      }

      loop = render.toJS;
      // The atlas is often already warm. Submit the first frame now, in
      // the same turn that finished preparing the real board.
      render(0);
    } catch (_) {
      if (_pending == job) _finish(false);
    }
  }

  void _draw(
    _Frame frame,
    _Atlas atlas,
    Size size,
    double t,
    _Dissolve? burn,
    web.HTMLCanvasElement ground,
  ) {
    final cue = frame.effects.cue, event = cue.event;
    final ctx = _ctx;
    ctx.save();
    final shake = frame.shake(t);
    if (shake != Offset.zero) ctx.clearRect(0, 0, size.width, size.height);
    ctx.translate(shake.dx, shake.dy);
    ctx.drawImage(ground, 0, 0, size.width, size.height);
    for (final piece in frame.pieces) {
      final uid = piece.uid;
      if (_baked.contains(uid)) continue;
      final (:rect, :scale) = frame.pose(piece, t);
      final struck =
          event.target == uid &&
          event.type == EventType.damage &&
          (event.value ?? 0) > 0;
      final dying =
          event.type == EventType.death && event.source == uid ||
          cue.lethal && event.target == uid;
      ctx
        ..save()
        ..translate(rect.center.dx, rect.center.dy)
        ..scale(scale, scale)
        ..translate(-rect.width / 2, -rect.height / 2);
      if (dying && burn != null && t > 0) {
        burn.paint(ctx, atlas, t);
      } else {
        atlas.draw(ctx, uid, Offset.zero);
      }
      if (struck || dying) {
        final flash = struck ? math.pow(1 - t, 3).toDouble() : 0.0;
        final width = struck ? 4.0 : 1.1;
        ctx
          ..globalAlpha = dying ? 1 - t : 1
          ..strokeStyle = css(
            Color.lerp(
              const Color(0xff9d8564),
              const Color(0xfff1e8d2),
              flash,
            )!,
          ).toJS
          ..lineWidth = width
          ..beginPath()
          ..roundRect(
            width / 2,
            width / 2,
            rect.width - width,
            rect.height - width,
            5.toJS,
          )
          ..stroke();
      }
      ctx.restore();
    }
    frame.effects.draw(_fx, size, t);
    if (frame.label case final label?) {
      ctx.globalAlpha = 1 - t * t * t;
      atlas.draw(ctx, Plate.label, label(t));
    }
    ctx.restore();
  }

  void _finish(bool shown, {bool handoff = false}) {
    if (!handoff) {
      _follow = null;
      _ground = null;
      _baked.clear();
    }
    if (_handle case final handle?) web.window.cancelAnimationFrame(handle);
    _handle = null;
    _tryWarm = null;
    _frame = null;
    _motion = null;
    _banner?.remove();
    _banner = null;
    if (!handoff) {
      final layer = _occluded;
      _occluded = null;
      if (layer != null && layer.attached) {
        layer.covered = false;
        // Keep the last presented frame until Flutter has drawn the next
        // board. Never let an older completion hide a newer cue.
        final token = _retiring = Object();
        final binding = WidgetsBinding.instance;
        binding.addPostFrameCallback((_) {
          if (!_closed && _retiring == token) {
            _retiring = null;
            _element.style.display = 'none';
          }
        });
        binding.scheduleFrame();
      } else if (_retiring == null) {
        _element.style.display = 'none';
      }
    }
    final job = _pending;
    _pending = null;
    job?.complete(shown);
  }

  @override
  void stop() => _finish(true);
  @override
  void detach() {
    prime(idle: false);
    _finish(false);
  }

  @override
  void close() {
    _closed = true;
    _idle?.cancel();
    stop();
    _keys.clear();
    _parts.clear();
    _cache = null;
    _element.remove();
    _element
      ..width = 0
      ..height = 0;
  }
}

final class _Frame {
  _Frame(
    this.effects,
    this.pieces,
    this.pose,
    this.shake,
    this.label,
    this.markings,
  );
  final void Function(FxSurface) markings;
  final BattleEffects effects;
  final List<Piece> pieces;
  final CardPose Function(Piece, double) pose;
  final Offset Function(double) shake;
  final Offset Function(double)? label;
}
