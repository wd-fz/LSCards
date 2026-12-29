import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/desk.dart';
import '../state/session.dart';
import 'battle/screen.dart';
import 'cards/art.dart';
import 'cards/battle_card.dart';
import 'style.dart';
import 'words.dart';

class TrainingLink extends StatelessWidget {
  const TrainingLink({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const ValueKey('open-training'),
    icon: const Icon(Icons.school_outlined, size: 21),
    label: Text(context.tr('training.title')),
    onPressed: () => push<void>(context, const TrainingScreen()),
  );
}

class TrainingScreen extends ConsumerStatefulWidget {
  const TrainingScreen({super.key, this.first = false});
  final bool first;

  @override
  ConsumerState<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends ConsumerState<TrainingScreen> {
  late final resources = ref.read(resourcesProvider);
  late final builtIn = ref.read(deskProvider).trainingPack;
  late final course = TrainingLesson.load(builtIn, resources.store);

  @override
  void initState() {
    super.initState();
    if (widget.first) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final lessons = await course;
        if (mounted && lessons.isNotEmpty) await _play(lessons, 0);
      });
    }
  }

  Future<void> _play(List<TrainingLesson> lessons, int index) async {
    while (mounted) {
      final lesson = lessons[index];
      var tutorial = false;
      if (index == 0) {
        try {
          tutorial = await resources.store.get('coach.v1') == null;
          if (tutorial) await resources.store.put('coach.v1', 'seen');
        } catch (_) {}
      }
      if (!mounted) return;
      final game = lesson.start();
      final go = await push<bool>(
        context,
        BattleScreen(pack: builtIn, session: game, tutorial: tutorial),
      );
      if (!mounted) return;
      setState(() {});
      if (go != true) return;
      if (game.solved && lesson.hasNext) index++;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<TrainingLesson>>(
    future: course,
    builder: (context, snapshot) {
      final lessons = snapshot.data ?? [];
      final count = lessons.where((l) => l.best != null).length;
      return FieldPage(
        title: context.tr('training.title'),
        subtitle: 'TACTICS',
        actions: [
          if (lessons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                context.tr('training.counter', count, lessons.length),
                style: heading(14, color: Tone.mint),
              ),
            ),
        ],
        body: snapshot.hasError
            ? Center(child: Text(context.tr('training.badData')))
            : !snapshot.hasData
            ? const Center(child: CircularProgressIndicator())
            : _course(lessons),
      );
    },
  );

  Widget _course(List<TrainingLesson> lessons) {
    if (lessons.isEmpty) {
      return Center(child: Text(context.tr('training.badData')));
    }
    final chapters = [
      const [1, 2, 3, 4],
      const [5, 6, 7, 8, 10, 13],
      const [9, 11, 12, 14, 15, 16, 17, 18],
      [for (var i = 19; i <= lessons.length; i++) i],
    ];
    final next = chapters
        .expand((x) => x)
        .firstWhere(
          (i) => i <= lessons.length && lessons[i - 1].best == null,
          orElse: () => 1,
        );
    final title = context.tr('training.${lessons[next - 1].id}.title');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: LayoutBuilder(
          builder: (_, c) {
            final compact = c.maxWidth < 600 || c.maxHeight < 450;
            final large = MediaQuery.textScalerOf(context).scale(14) > 19;
            final columns = large
                ? (c.maxWidth < 640 ? 1 : 2)
                : (c.maxWidth >= 1024
                      ? 4
                      : c.maxWidth >= 600
                      ? 3
                      : 2);
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 12,
                  ),
                  child: FilledButton.icon(
                    key: const ValueKey('training-continue'),
                    icon: const Icon(Icons.play_arrow),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        context.tr(
                          'ui.recommend',
                          next.toString().padLeft(2, '0'),
                          title,
                        ),
                      ),
                    ),
                    onPressed: () => _play(lessons, next - 1),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Text(
                        context.tr('training.goal'),
                        style: heading(16, color: Tone.secondary),
                      ),
                      for (final (chapter, numbers) in chapters.indexed) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            context.tr('ui.ch$chapter'),
                            style: heading(19, color: Tone.gold),
                          ),
                        ),
                        GridView.count(
                          shrinkWrap: true,
                          primary: false,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: columns,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          mainAxisExtent: large
                              ? 278
                              : compact
                              ? 164
                              : 214,
                          children: [
                            for (final i in numbers)
                              if (i <= lessons.length)
                                _item(
                                  lessons[i - 1],
                                  i - 1,
                                  compact,
                                  () => _play(lessons, i - 1),
                                ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _item(
    TrainingLesson lesson,
    int index,
    bool compact,
    VoidCallback onTap,
  ) {
    final pack = builtIn;
    final title = context.tr('training.${lesson.id}.title');
    final topic = context.tr('training.${lesson.id}.topic');
    final def = pack.rules[lesson.cover];
    final done = lesson.best != null;
    final color = done ? Tone.mint : Tone.gold;
    return Semantics(
      button: true,
      label:
          '$title · $topic · ${context.tr('training.cp', lesson.credits)}${done ? ' · ${context.tr('training.best', lesson.best)}' : ''}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Tone.ground,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: done ? const BorderSide(color: Tone.mint) : thin,
          borderRadius: corners,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CardArt(
              bytes: pack.artwork(lesson.cover),
              look: pack.style(lesson.cover),
              kind: def.kind,
              tint: factionColor(pack, def.faction),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x80061314),
                    Color(0x10061314),
                    Color(0xb9091719),
                    Color(0xff081617),
                  ],
                  stops: [0, .31, .68, 1],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? 10 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        color: color,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        child: Text(
                          (index + 1).toString().padLeft(2, '0'),
                          style: figures(17, color: Tone.deep),
                        ),
                      ),
                      const Spacer(),
                      if (done) ...[
                        const Icon(
                          Icons.check_circle,
                          size: 17,
                          color: Tone.mint,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          context.tr('training.best', lesson.best),
                          style: heading(12, color: Tone.mint, spacing: 0),
                        ),
                      ] else ...[
                        const Icon(
                          Icons.hexagon_rounded,
                          color: Tone.gold,
                          size: 15,
                        ),
                        const SizedBox(width: 4),
                        Text('${lesson.credits}', style: figures(18)),
                      ],
                    ],
                  ),
                  const Spacer(),
                  Text(title, style: heading(compact ? 17 : 22)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          topic,
                          style: TextStyle(
                            fontSize: compact ? 12 : 14,
                            color: Tone.secondary,
                          ),
                        ),
                      ),
                      Icon(
                        done
                            ? Icons.refresh_rounded
                            : Icons.arrow_forward_rounded,
                        size: 18,
                        color: color,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('training-${lesson.id}'),
                onTap: onTap,
                hoverColor: const Color(0x23ffd57b),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
