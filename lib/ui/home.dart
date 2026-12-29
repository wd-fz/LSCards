import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/core.dart';
import '../pack/image_limits.dart';
import '../state/desk.dart';
import '../state/match_controller.dart';
import '../state/session.dart';
import 'battle/replay.dart';
import 'battle/screen.dart';
import 'cards/artwork_image.dart';
import 'deck_builder/shelf.dart';
import 'editor/mod_workshop.dart';
import 'friends/hub.dart';
import 'history.dart';
import 'manual.dart';
import 'settings.dart';
import 'setup.dart';
import 'style.dart';
import 'training.dart';
import 'words.dart';

class CommandHome extends ConsumerStatefulWidget {
  const CommandHome({super.key});
  @override
  ConsumerState<CommandHome> createState() => _CommandHomeState();
}

class _CommandHomeState extends ConsumerState<CommandHome> {
  bool _starting = false;
  int _progress = 0;
  int _total = 28;
  Future<void> _progressOfCourse() async {
    final r = ref.read(resourcesProvider);
    try {
      final base = ref.read(deskProvider).trainingPack;
      final course = await TrainingLesson.load(base, r.store);
      if (mounted && identical(ref.read(deskProvider).trainingPack, base)) {
        setState(() {
          _progress = course.where((l) => l.best != null).length;
          _total = course.length;
        });
      }
    } on FormatException {
      return;
    }
  }

  Future<void> _train({bool first = false}) async {
    await push<void>(context, TrainingScreen(first: first));
    if (mounted) await _progressOfCourse();
  }

  @override
  void initState() {
    super.initState();
    _progressOfCourse();
    if (Uri.base.fragment.startsWith('join=')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) push<void>(context, const FriendHub());
      });
    }
    if (ref.read(resourcesProvider).restoreFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notice(context, context.tr('editor.restoreFailed'));
      });
    }
  }

  Future<void> _newOrResume({bool resume = false}) async {
    if (_starting) return;
    final desk = ref.read(deskProvider);
    final controller = ref.read(deskProvider.notifier);
    _starting = true;
    try {
      late PlaySession session;
      if (resume) {
        try {
          session = await controller.resume();
        } catch (_) {
          if (mounted &&
              await ask(
                context,
                context.tr('badSave'),
                context.tr('discardSave'),
                confirm: context.tr('delete'),
              )) {
            await controller.discard();
          }
          return;
        }
      } else {
        if (desk.playable.isEmpty) {
          notice(context, context.tr('noDeck'));
          return;
        }
        final setup = await push<Lineup>(context, SortieSetup(desk: desk));
        if (!mounted || setup == null) return;
        session = await controller.start(setup);
      }
      while (true) {
        if (!mounted) break;
        bool change = false;
        final again = await push<bool>(
          context,
          BattleScreen(
            session: session,
            onNewDeck: () {
              change = true;
              Navigator.pop(context, false);
            },
            pack: session.pack,
            openReplay: (timeline, frame) => push<void>(
              context,
              ReplayScreen(
                pack: session.pack,
                timeline: timeline,
                startAt: frame,
              ),
            ),
          ),
        );
        if (change && mounted) {
          await controller.refresh();
          if (!mounted) break;
          final setup = await push<Lineup>(
            context,
            SortieSetup(desk: ref.read(deskProvider)),
          );
          if (!mounted || setup == null) break;
          session = await controller.start(setup);
          continue;
        }
        if (again != true || !mounted) break;
        session = await session.rematch(
          desk.pack,
          DateTime.now().microsecondsSinceEpoch & XorShift32.mask,
        );
      }
      await controller.refresh();
    } finally {
      _starting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final desk = ref.watch(deskProvider);
    ref.listen(
      deskProvider.select((d) => d.trainingPack),
      (_, _) => _progressOfCourse(),
    );
    final base = desk.builtIn;
    final pack = desk.pack;
    final cover = pack.artwork(pack.id);
    final art = cover != null && allowsArtwork(cover)
        ? cover
        : base.artwork(base.id);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, c) {
          final portable = c.maxWidth < c.maxHeight * .96;
          final compact = c.maxHeight < 530;
          final inset = math.min(66.0, c.maxWidth * (portable ? .055 : .042));
          return Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Tone.deep),
              if (art != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: portable ? c.maxHeight * .68 : c.maxHeight,
                  child: Image(
                    image: artworkImage(art),
                    fit: BoxFit.cover,
                    alignment: portable
                        ? const Alignment(.72, -.23)
                        : const Alignment(.39, -.22),
                    excludeFromSemantics: true,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              if (portable)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x8a0b1718),
                        Color(0x020c191b),
                        Color(0x080c191b),
                        Color(0xec0d1b1d),
                        Tone.deep,
                      ],
                      stops: [0, .12, .31, .58, .67],
                    ),
                  ),
                )
              else ...[
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xc006171a),
                        Color(0x68091819),
                        Color(0x1007181a),
                        Colors.transparent,
                      ],
                      stops: [0, .31, .57, 1],
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x7206181a),
                        Colors.transparent,
                        Colors.transparent,
                        Color(0xb00b191b),
                      ],
                      stops: [0, .16, .68, 1],
                    ),
                  ),
                ),
              ],
              SafeArea(
                minimum: EdgeInsets.symmetric(
                  horizontal: inset,
                  vertical: compact ? 2 : math.min(24, c.maxHeight * .021),
                ),
                child: Column(
                  children: [
                    _top(compact, portable, base.name(base.id)),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, space) {
                          final width = math.min(
                            portable
                                ? 400.0
                                : math.max(304.0, c.maxWidth * .331),
                            430.0,
                          );
                          final left = portable
                              ? 0.0
                              : math.min(c.maxWidth * .049, 76.0);
                          return Align(
                            alignment: portable
                                ? Alignment.bottomCenter
                                : const Alignment(-1, -.03),
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: left,
                                bottom: portable
                                    ? math.min(46, space.maxHeight * .045)
                                    : 0,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: width),
                                child: SingleChildScrollView(
                                  child: _menu(desk, compact, portable),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (!compact) _foot(desk, portable),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _top(bool compact, bool portable, String title) => Row(
    children: [
      CommandMark(size: compact ? 30 : 36),
      const SizedBox(width: 9),
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              context.tr('ui.edition', title),
              style: heading(compact ? 14 : 16, spacing: 1.2),
            ),
          ),
        ),
      ),
      if (portable)
        _icon(
          'manual',
          Icons.menu_book_outlined,
          () => push<void>(context, const FieldManual()),
        )
      else
        TextButton.icon(
          key: const ValueKey('home-manual'),
          style: TextButton.styleFrom(
            foregroundColor: Tone.paper,
            backgroundColor: const Color(0x860b1b1c),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          onPressed: () => push<void>(context, const FieldManual()),
          icon: const Icon(Icons.menu_book_outlined, size: 19),
          label: Text(context.tr('manual'), style: heading(14, spacing: .5)),
        ),
      const SizedBox(width: 9),
      _icon(
        'settings',
        Icons.settings_outlined,
        () => push<void>(context, const GameSettings()),
      ),
    ],
  );

  Widget _icon(String name, IconData icon, VoidCallback action) => IconButton(
    key: ValueKey('home-$name'),
    style: IconButton.styleFrom(
      shape: const RoundedRectangleBorder(borderRadius: corners),
      backgroundColor: const Color(0x990b1b1c),
      foregroundColor: Tone.paper,
    ),
    onPressed: action,
    tooltip: context.tr(name),
    icon: Icon(icon, size: 20),
  );

  Widget _menu(Desk desk, bool compact, bool portable) {
    final first =
        !desk.pending &&
        desk.stats.wins + desk.stats.losses + desk.stats.hotseat + _progress ==
            0;
    final last = desk.lastSetup;
    final saved = desk.summary;
    final small = MediaQuery.sizeOf(context).height < 700;
    final button = compact
        ? 43.0
        : small
        ? 48.0
        : 55.0;
    final gap = compact ? 7.0 : 10.0;
    final startLabel =
        first ||
            desk.pending ||
            last == null ||
            last['aNation'] is! String ||
            last['bNation'] is! String
        ? context.tr('ui.modeLocal')
        : context.tr(
            'ui.lastSetup',
            desk.pack.name(last['aNation'] as String),
            desk.pack.name(last['bNation'] as String),
            context.tr(
              last['mode'] == 'hotseat'
                  ? 'hotseat'
                  : 'difficulty.${last['level']}',
            ),
          );
    Widget tile(String id, IconData icon, String note, VoidCallback action) =>
        _MenuButton(
          id: id,
          icon: icon,
          height: button + (compact ? 6 : 14),
          onTap: action,
          note: note,
        );
    Widget pair(Widget a, Widget b) => Row(
      children: [
        Expanded(child: a),
        SizedBox(width: gap),
        Expanded(child: b),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact)
          FittedBox(
            fit: BoxFit.fitWidth,
            child: Text(
              'LSCards',
              style: const TextStyle(
                fontFamily: 'Barlow',
                fontSize: 90,
                fontWeight: FontWeight.w700,
                height: 1.15,
                letterSpacing: 4,
                color: Tone.paper,
                shadows: [
                  Shadow(
                    offset: Offset(0, 4),
                    color: Color(0x62051011),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          )
        else
          Text('LSCards', style: figures(48, spacing: 2)),
        if (!compact) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const SizedBox(
                width: 30,
                child: Divider(color: Tone.gold, thickness: 2),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    context.tr('ui.mission'),
                    style: heading(16, spacing: .5),
                  ),
                ),
              ),
            ],
          ),
        ],
        SizedBox(
          height: compact
              ? 10
              : portable
              ? 22
              : 30,
        ),
        _MenuButton(
          id: first
              ? 'ui.firstLesson'
              : desk.pending
              ? 'resume'
              : 'start',
          note: first
              ? context.tr('ui.intro')
              : !desk.pending
              ? startLabel
              : saved == null
              ? null
              : context.tr(
                  'ui.resume',
                  desk.pack.name(saved.faction),
                  saved.turn,
                ),
          icon: first ? Icons.school_outlined : Icons.play_arrow_rounded,
          height: button + (compact ? 12 : 21),
          main: true,
          onTap: first
              ? () => _train(first: true)
              : () => _newOrResume(resume: desk.pending),
        ),
        SizedBox(height: gap),
        pair(
          (first || desk.pending)
              ? tile(
                  'start',
                  Icons.smart_toy_outlined,
                  startLabel,
                  _newOrResume,
                )
              : tile(
                  'training.title',
                  Icons.track_changes_rounded,
                  context.tr('ui.courseProgress', _progress, _total),
                  _train,
                ),
          tile(
            'room.title',
            Icons.groups_outlined,
            context.tr('ui.modeFriend'),
            () => push<void>(context, const FriendHub()),
          ),
        ),
        SizedBox(height: gap),
        if (first || desk.pending)
          pair(
            tile(
              'training.title',
              Icons.track_changes_rounded,
              context.tr('ui.courseProgress', _progress, _total),
              _train,
            ),
            tile(
              'decks',
              Icons.style_outlined,
              context.tr('ui.modeBuild'),
              () => push<void>(context, const DeckShelf()),
            ),
          )
        else
          tile(
            'decks',
            Icons.style_outlined,
            context.tr('ui.modeBuild'),
            () => push<void>(context, const DeckShelf()),
          ),
        SizedBox(height: gap * .6),
        Row(
          children: [
            for (final (id, icon, page) in [
              ('editor', Icons.inventory_2_outlined, const ModWorkshop()),
              ('record', Icons.history_rounded, const BattleHistory()),
            ])
              Expanded(
                child: TextButton(
                  key: ValueKey('home-$id'),
                  onPressed: () => push<void>(context, page),
                  style: TextButton.styleFrom(
                    foregroundColor: Tone.paper,
                    backgroundColor: const Color(0x750d1b1d),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 18),
                        const SizedBox(width: 6),
                        Text(context.tr(id)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _foot(Desk desk, bool portable) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        const Icon(Icons.circle, color: Tone.mint, size: 7),
        const SizedBox(width: 9),
        Text(
          context.tr('local'),
          style: const TextStyle(
            color: Tone.secondary,
            fontSize: 12,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          'V.$appVersion',
          style: figures(13, color: Tone.dim, spacing: 1.3),
        ),
        const SizedBox(width: 15),
        if (!portable && desk.stats.wins + desk.stats.losses > 0) ...[
          const Icon(Icons.military_tech_outlined, color: Tone.gold, size: 19),
          const SizedBox(width: 4),
          Text('${context.tr('wins')}  ${desk.stats.wins}', style: heading(13)),
        ],
        Expanded(
          child: InkWell(
            onTap: () => push<void>(context, const ModWorkshop()),
            child: Text(
              '${desk.pack.name(desk.pack.id)} · ${context.tr('ui.change')}',
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Tone.secondary, fontSize: 12),
            ),
          ),
        ),
      ],
    ),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.id,
    required this.icon,
    required this.height,
    required this.onTap,
    this.main = false,
    this.note,
  });
  final String id;
  final String? note;
  final IconData icon;
  final double height;
  final VoidCallback onTap;
  final bool main;

  @override
  Widget build(BuildContext context) {
    final ink = main ? Tone.deep : Tone.paper;
    return Material(
      type: MaterialType.button,
      color: main ? Tone.gold : const Color(0xd2112526),
      shape: RoundedRectangleBorder(
        borderRadius: corners,
        side: BorderSide(
          color: main ? const Color(0xffffcb7e) : const Color(0x755f7a72),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('home-$id'),
        onTap: onTap,
        hoverColor: main ? Colors.white24 : const Color(0x2c85cabb),
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              SizedBox(
                width: main ? 60 : 41,
                child: Icon(
                  icon,
                  color: main ? ink : Tone.gold,
                  size: main ? 26 : 22,
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.tr(id),
                          style: heading(
                            main ? 21 : 16,
                            color: ink,
                            spacing: main ? 2 : .6,
                          ),
                        ),
                        if (note != null)
                          ExcludeSemantics(
                            child: Text(
                              note!,
                              style: TextStyle(
                                fontSize: 12,
                                color: main ? ink : Tone.secondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (main) Icon(Icons.arrow_forward_rounded, color: ink, size: 24),
              SizedBox(width: main ? 18 : 8),
            ],
          ),
        ),
      ),
    );
  }
}
