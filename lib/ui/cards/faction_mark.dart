import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../pack/kpack.dart';
import '../style.dart';
import 'artwork_image.dart';
import 'insignia.dart';

/// Look up the seal by faction ID, including on allied and recoloured cards.
/// The fixed backing gives both light and dark custom artwork a clear edge.
class FactionMark extends StatelessWidget {
  const FactionMark({
    super.key,
    required this.pack,
    required this.faction,
    required this.size,
    this.draft,
    this.editing = false,
    this.embedded = false,
  });

  final KPack pack;
  final String faction;
  final double size;
  final Uint8List? draft;
  final bool editing, embedded;

  @override
  Widget build(BuildContext context) {
    final bytes = editing ? draft : pack.factionIcon(faction);
    final seal = CustomPaint(painter: NationSeal(faction, Tone.paper));
    return Semantics(
      label: pack.name(faction),
      child: Container(
        key: ValueKey('crest-$faction'),
        width: size,
        height: size,
        padding: EdgeInsets.all(size * (bytes == null ? .105 : .055)),
        decoration: embedded
            ? null
            : BoxDecoration(
                color: Tone.deep,
                shape: BoxShape.circle,
                border: Border.all(color: Tone.brass, width: size * .045),
              ),
        child: bytes == null
            ? seal
            : ClipOval(
                child: Image(
                  image: artworkImage(bytes),
                  gaplessPlayback: false,
                  fit: BoxFit.contain,
                  frameBuilder: (_, image, frame, _) =>
                      frame == null ? seal : image,
                  errorBuilder: (_, _, _) => seal,
                ),
              ),
      ),
    );
  }
}
