import 'package:material_ui/material_ui.dart';

import '../../pack/card_draft.dart';
import '../../pack/kpack.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

class ArtControls extends StatelessWidget {
  const ArtControls({
    super.key,
    required this.draft,
    required this.pack,
    required this.onChanged,
    required this.pick,
    required this.templates,
  });
  final CardDraft draft;
  final KPack pack;
  final ValueChanged<CardDraft> onChanged;
  final VoidCallback pick, templates;

  Future<void> _browse(BuildContext context) async {
    final pool = pack.rules.cards.values
        .where((c) => pack.artwork(c.id) != null)
        .toList();
    final result = await showDialog<String>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(15),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 710, maxHeight: 570),
          child: Column(
            children: [
              ListTile(
                title: Text(context.tr('editor.reuse'), style: heading(17)),
                trailing: IconButton(
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  itemCount: pool.length,
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: illustrationRatio,
                  ),
                  itemBuilder: (_, i) {
                    final card = pool[i];
                    final id = card.id;
                    return ClipRRect(
                      borderRadius: corners,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CardArt(
                            bytes: pack.artwork(id),
                            look: pack.style(id),
                            kind: card.kind,
                            tint: factionColor(pack, card.faction),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 6,
                              ),
                              color: Colors.black54,
                              child: Text(
                                pack.name(id),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: heading(12, spacing: 0),
                              ),
                            ),
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: ValueKey('art-$id'),
                              onTap: () => Navigator.pop(c, id),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    final previous = draft.look;
    onChanged(
      draft.copyWith(
        clearImage: true,
        look: pack
            .style(result)
            .copyWith(
              ink: previous.ink,
              vignette: previous.vignette,
              foil: previous.foil,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = draft.look;
    final hasArt =
        draft.image != null || pack.files.containsKey('assets/art/${look.art}');
    void update(Appearance next) => onChanged(draft.copyWith(look: next));
    Widget slider(
      String id,
      double value,
      Appearance Function(double v) adjust, {
      double min = 0,
      double max = 1,
    }) {
      return Row(
        children: [
          SizedBox(
            width: 62,
            child: Text(
              context.tr('editor.$id'),
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            child: Slider(
              key: ValueKey('look-$id'),
              min: min,
              max: max,
              value: value,
              onChanged: (v) => update(adjust((v * 100).roundToDouble() / 100)),
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              value.toStringAsFixed(2),
              textAlign: TextAlign.right,
              style: figures(16, color: Tone.gold),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('upload-art'),
          onPressed: pick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(context.tr('editor.upload')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('reuse-art'),
          onPressed: pack.rules.cards.keys.any((id) => pack.artwork(id) != null)
              ? () => _browse(context)
              : null,
          icon: const Icon(Icons.photo_library_outlined),
          label: Text(context.tr('editor.reuse')),
        ),
        const SizedBox(height: 8),
        Note(context.tr('editor.artTip')),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('art-templates'),
          onPressed: templates,
          icon: const Icon(Icons.crop_portrait_outlined),
          label: Text(context.tr('editor.templates')),
        ),
        if (hasArt) ...[
          const Divider(height: 20),
          slider(
            'zoom',
            look.zoom,
            (v) => look.copyWith(zoom: v),
            min: 1,
            max: 4,
          ),
          slider('panX', look.x, (v) => look.copyWith(x: v), min: -1),
          slider('panY', look.y, (v) => look.copyWith(y: v), min: -1),
          slider('ink', look.ink, (v) => look.copyWith(ink: v)),
          slider('vignette', look.vignette, (v) => look.copyWith(vignette: v)),
        ] else ...[
          gutter,
          Note(context.tr('editor.noPicture')),
        ],
        SwitchListTile(
          key: const ValueKey('look-foil'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('editor.foil'), style: heading(14)),
          value: look.foil,
          onChanged: (v) => update(look.copyWith(foil: v)),
        ),
        if (hasArt)
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                key: const ValueKey('reset-camera'),
                icon: const Icon(Icons.restart_alt, size: 18),
                onPressed: () => update(
                  look.copyWith(x: 0, y: 0, zoom: 1, ink: 0, vignette: .16),
                ),
                label: Text(context.tr('editor.reset')),
              ),
              TextButton.icon(
                key: const ValueKey('use-symbol'),
                icon: const Icon(Icons.shield_outlined, size: 16),
                onPressed: () => onChanged(
                  draft.copyWith(
                    look: Appearance(foil: look.foil),
                    clearImage: true,
                  ),
                ),
                label: Text(context.tr('editor.symbol')),
              ),
            ],
          ),
      ],
    );
  }
}
