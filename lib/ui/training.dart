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
  const TrainingScreen({super.key});

  @override
  ConsumerState<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends ConsumerState<TrainingScreen> {
  late final resources = ref.read(resourcesProvider);
  late final course = TrainingLesson.load(resources.base, resources.store);

  Future<void> _play(List<TrainingLesson> lessons, int index) async {
    while (mounted) {
      final lesson = lessons[index];
      final game = lesson.start();
      final go = await push<bool>(
        context,
        BattleScreen(pack: resources.base, session: game),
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
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final wide = c.maxWidth >= 928;
                      final compact = c.maxWidth < 530 || c.maxHeight < 450;
                      final gap = compact ? 10.0 : 18.0;
                      return ListView(
                        shrinkWrap: true,
                        padding: EdgeInsets.all(gap),
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.gps_fixed_rounded,
                                color: Tone.gold,
                                size: 23,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  context.tr('training.goal'),
                                  style: heading(compact ? 17 : 22),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(
                            context.tr('training.intro'),
                            style: TextStyle(
                              color: Tone.secondary,
                              fontSize: compact ? 12 : 14,
                            ),
                          ),
                          SizedBox(height: gap + 5),
                          GridView.count(
                            primary: false,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: wide ? 4 : 2,
                            crossAxisSpacing: gap,
                            mainAxisSpacing: gap,
                            mainAxisExtent: compact
                                ? 164
                                : wide
                                ? (c.maxHeight * .37).clamp(192.0, 258.0)
                                : 216,
                            children: [
                              for (final (i, lesson) in lessons.indexed)
                                _item(
                                  lesson,
                                  i,
                                  compact,
                                  () => _play(lessons, i),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
      );
    },
  );

  Widget _item(
    TrainingLesson lesson,
    int index,
    bool compact,
    VoidCallback onTap,
  ) {
    final pack = resources.base;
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
