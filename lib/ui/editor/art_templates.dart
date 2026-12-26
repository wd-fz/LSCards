import 'package:material_ui/material_ui.dart';

import '../../pack/card_draft.dart';
import '../../pack/kpack.dart';
import '../../state/workshop_files.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../cards/card_frame.dart';
import '../setup.dart';
import '../share.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

/// Template prompts are scratch text, independent of the card's saved name,
/// effects, image and camera. Only an explicit save writes a PNG.
Future<void> showArtTemplates(
  BuildContext context,
  KPack pack,
  CardDraft draft,
  WorkshopFiles files,
) async {
  final card = draft.card;
  final tint = factionColor(pack, card.faction);
  final color =
      '#${tint.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
  final frame = CardFrame(isUnit: card.kind.isUnit, tint: tint, blank: true);
  final art = draft.image ?? pack.files['assets/art/${draft.look.art}'];
  final theme = pack.lookup('artTheme.${card.faction}')?.trim() ?? '';
  final style = theme.isEmpty ? context.tr('editor.theme') : theme;
  final prompts = {
    'frame': context.tr(
      frame.isUnit ? 'editor.unitPrompt' : 'editor.otherPrompt',
      style,
      context.tr('editor.material'),
      color,
    ),
    'illustration': context.tr(
      'editor.artPrompt',
      draft.title.trim().isEmpty
          ? context.tr('editor.subject')
          : draft.title.trim(),
      style,
      color,
    ),
  };

  var tab = 'frame';
  final save = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, change) {
        final isFrame = tab == 'frame';
        final compact = MediaQuery.sizeOf(c).height < 680;
        final content = SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(c.tr('editor.templates'), style: heading(18)),
                  ),
                  IconButton(
                    tooltip: c.tr('close'),
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(c),
                  ),
                ],
              ),
              ChoiceStrip<String>(
                values: prompts.keys.toList(),
                label: (id) => c.tr('editor.$id'),
                selected: tab,
                onChanged: (id) => change(() => tab = id),
              ),
              gutter,
              if (isFrame)
                SizedBox(
                  width: compact ? 140 : 200,
                  child: AspectRatio(
                    aspectRatio: CardFrame.ratio,
                    child: CustomPaint(painter: frame),
                  ),
                )
              else if (art != null)
                SizedBox(
                  width: compact ? 260 : 360,
                  child: AspectRatio(
                    aspectRatio: illustrationRatio,
                    child: CardArt(
                      bytes: art,
                      look: draft.look.copyWith(ink: 0, vignette: 0),
                      kind: card.kind,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Note(
                c.tr(
                  !isFrame
                      ? 'editor.artSource'
                      : frame.isUnit
                      ? 'editor.frameUnit'
                      : 'editor.frameOther',
                ),
              ),
              gutter,
              BoundText(
                key: ValueKey(tab),
                id: 'template-prompt',
                value: prompts[tab]!,
                label: c.tr('editor.prompt'),
                lines: compact ? 3 : 5,
                onChanged: (value) => prompts[tab] = value,
              ),
            ],
          ),
        );
        const buttonPadding = EdgeInsets.symmetric(horizontal: 6);
        final actions = Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('copy-prompt'),
                style: OutlinedButton.styleFrom(padding: buttonPadding),
                onPressed: () {
                  Navigator.pop(c);
                  copyText(context, prompts[tab]!);
                },
                icon: const Icon(Icons.copy, size: 17),
                label: Text(c.tr('editor.copyPrompt')),
              ),
            ),
            if (isFrame || art != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('save-template'),
                  style: FilledButton.styleFrom(padding: buttonPadding),
                  onPressed: () => Navigator.pop(c, tab),
                  icon: const Icon(Icons.download, size: 19),
                  label: Text(c.tr('editor.savePng')),
                ),
              ),
            ],
          ],
        );
        return Dialog(
          insetPadding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 490),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: content),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: actions,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (save == null || !context.mounted) return;
  final bytes = save == 'frame'
      ? await paintPng(frame, CardFrame.templateSize)
      : await illustrationPng(art!, draft.look);
  if (!context.mounted) return;
  final id = CardLinter.identifier.hasMatch(card.id) ? card.id : 'card';
  final name = '$id-$save.png';
  if (await files.save(name, bytes) && context.mounted) {
    notice(context, context.tr('editor.exported', name));
  }
}
