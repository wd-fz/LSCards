import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../pack/description.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';

/// Keep the board target and drop gap fixed. Only the hand position is still
/// undecided, and all choices come from the acting seat's legal actions.
Future<Play?> chooseConversionCard(
  BuildContext context,
  KPack pack,
  PlayerView view,
  Play route,
) {
  final developing = route.option != null;
  String id(Play p) => p.option ?? view.hand[p.handTarget!];
  int position(Play p) => developing
      ? view.legal.indexOf(p)
      : view.handOrder.indexOf(p.handTarget!);
  final options =
      view.legal
          .whereType<Play>()
          .where(
            (p) =>
                p.index == route.index &&
                p.slot == route.slot &&
                p.target == route.target &&
                (developing ? p.option != null : p.handTarget != null),
          )
          .toList()
        ..sort((a, b) => position(a).compareTo(position(b)));
  final card = pack.rules[view.hand[route.index]];
  if (card.options.isNotEmpty) {
    final words = RuleText(context.tr, pack.name);
    return showDialog<Play>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (c) => SimpleDialog(
        key: const ValueKey('advanced-choice'),
        title: Text(
          c.tr('advanced.pick', pack.name(card.id)),
          style: heading(18),
        ),
        insetPadding: const EdgeInsets.all(12),
        children: [
          for (final play in options)
            if (card.options[play.option] case final a?)
              ListTile(
                key: ValueKey('advanced-${play.option}'),
                title: Text(
                  a.skill.isEmpty
                      ? c.tr('advanced.option', options.indexOf(play) + 1)
                      : a.skill,
                  style: heading(16, color: Tone.gold),
                ),
                subtitle: Text(
                  a.effects.map(words.effect).join(c.tr('sep.then')),
                ),
                onTap: () => Navigator.pop(c, play),
              ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.tr('cancel')),
          ),
        ],
      ),
    );
  }
  if (card.maneuver == Maneuver.sabreChoice) {
    return _chooseSabre(context, pack, card, options);
  }
  final results = {
    for (final a in card.abilities)
      for (final e in a.effects)
        if (e.choosesHand) pack.name(e.token!),
  };
  return showDialog<Play>(
    context: context,
    // The first post-selection gesture belongs to the new hand immediately.
    animationStyle: AnimationStyle.noAnimation,
    builder: (c) => Dialog(
      key: const ValueKey('convert-choice'),
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 684),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.tr(developing ? 'play.develop' : 'play.convert'),
                          style: heading(18),
                        ),
                        Text(
                          developing
                              ? c.tr('play.developHint')
                              : c.tr('play.convertHint', results.join('、')),
                          style: heading(14, color: Tone.gold),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('convert-cancel'),
                    onPressed: () => Navigator.pop(c),
                    child: Text(c.tr('cancel')),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final option in options)
                      Semantics(
                        button: true,
                        label:
                            '${options.indexOf(option) + 1} · ${pack.name(id(option))}',
                        child: InkWell(
                          key: ValueKey(
                            'convert-choice-${option.option ?? option.handTarget}',
                          ),
                          onTap: () => Navigator.pop(c, option),
                          child: SizedBox(
                            width: MediaQuery.sizeOf(c).height < 430
                                ? 116
                                : 145,
                            child: AspectRatio(
                              aspectRatio: BattleCardWidget.ratio,
                              child: IgnorePointer(
                                child: BattleCardWidget(
                                  pack: pack,
                                  card: pack.rules[id(option)],
                                  tilt: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<Play?> _chooseSabre(
  BuildContext context,
  KPack pack,
  CardDef card,
  List<Play> options,
) => showDialog<Play>(
  context: context,
  animationStyle: AnimationStyle.noAnimation,
  builder: (c) {
    Widget tile(Play play) {
      final choice = SabreChoice.values.byName(play.option!);
      final (icon, tone) = switch (choice) {
        SabreChoice.guard => (Icons.shield_outlined, Tone.mint),
        SabreChoice.armor => (Icons.security, Tone.gold),
        SabreChoice.attack => (Icons.flash_on, Tone.red),
      };
      final attack = card.attack + (choice == SabreChoice.attack ? 3 : 0);
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: Color.alphaBlend(tone.withValues(alpha: .08), Tone.deep),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: tone.withValues(alpha: .58)),
            ),
            child: InkWell(
              key: ValueKey('sabre-${choice.name}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => Navigator.pop(c, play),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 14,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: tone, size: 32),
                    const SizedBox(height: 9),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        c.tr('play.${choice.name}'),
                        style: heading(19, color: tone),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('$attack / ${card.health}', style: heading(15)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Dialog(
      key: const ValueKey('sabre-choice'),
      insetPadding: const EdgeInsets.all(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 450),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(pack.name(card.id), style: heading(20)),
                          Text(
                            c.tr('play.sabre'),
                            style: heading(14, color: Tone.secondary),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('convert-cancel'),
                      onPressed: () => Navigator.pop(c),
                      child: Text(c.tr('cancel')),
                    ),
                  ],
                ),
              ),
              Row(children: options.map(tile).toList()),
            ],
          ),
        ),
      ),
    );
  },
);
