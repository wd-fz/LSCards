import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

import '../../pack/card_draft.dart';
import '../../pack/image_limits.dart';
import '../../pack/kpack.dart';
import '../../state/workshop_files.dart';
import '../cards/art.dart';
import '../cards/artwork_image.dart';
import '../cards/battle_card.dart';
import '../cards/card_frame.dart';
import '../cards/field_print.dart';
import '../style.dart';
import '../words.dart';

/// Preview and capture the very same print. The screen fit is outside the
/// boundary, so phone size, scroll position and device pixel ratio do not
/// affect the exported dimensions. No hover tilt, shadow or animated foil.
Future<void> exportCardPrint(
  BuildContext context,
  KPack pack,
  CardDraft draft,
  String description,
  WorkshopFiles files,
) async {
  final card = draft.card;
  final bytes = draft.image ?? pack.files['assets/art/${draft.look.art}'];
  final tint = factionColor(pack, card.faction);
  for (final image in [bytes, pack.factionIcon(card.faction)].nonNulls) {
    if (!allowsArtwork(image)) {
      notice(context, context.tr('editor.imageBad'));
      return;
    }
    bool failed = false;
    await precacheImage(
      artworkImage(image),
      context,
      onError: (_, _) => failed = true,
    );
    if (!context.mounted) return;
    if (failed) {
      notice(context, context.tr('editor.imageBad'));
      return;
    }
  }
  final printKey = GlobalKey();
  final face = RepaintBoundary(
    key: printKey,
    child: SizedBox.fromSize(
      size: CardFrame.face,
      child: ClipRRect(
        borderRadius: corners,
        child: FieldPrint(
          pack: pack,
          card: card,
          title: draft.title,
          nation: pack.name(card.faction),
          description: description,
          mountain: 0,
          known: false,
          morale: 0,
          tint: tint,
          art: CardArt(
            bytes: bytes,
            kind: card.kind,
            look: draft.look,
            tint: tint,
          ),
        ),
      ),
    ),
  );
  late Future<ui.Image> capture;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 396, maxHeight: 678),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(c.tr('editor.print'), style: heading(18)),
                  ),
                  IconButton(
                    tooltip: c.tr('close'),
                    onPressed: () => Navigator.pop(c),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(
                child: FittedBox(
                  child: MediaQuery.withNoTextScaling(child: face),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  c.tr('editor.printSize'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Tone.secondary, fontSize: 13),
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('save-print'),
                onPressed: () {
                  final boundary =
                      printKey.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary;
                  capture = boundary.toImage(pixelRatio: 5);
                  Navigator.pop(c, true);
                },
                icon: const Icon(Icons.download, size: 19),
                label: Text(c.tr('editor.savePng')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (confirmed != true) return;
  final image = await capture;
  final Uint8List png;
  try {
    png = await encodePng(image);
  } finally {
    image.dispose();
  }
  if (!context.mounted) return;
  final id = CardLinter.identifier.hasMatch(card.id) ? card.id : 'card';
  final name = '$id-card.png';
  if (await files.save(name, png) && context.mounted) {
    notice(context, context.tr('editor.exported', name));
  }
}
