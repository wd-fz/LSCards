import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';

import 'bundled_pack.dart';

/// Verify a .kpack and optionally finished replays from simulate.dart (JSON)
/// or the game's copy button (LSR1). Does not write or activate a pack.
void main(List<String> args) {
  final expanded =
      args.firstOrNull == '--mod' || args.firstOrNull == '--addons';
  if (expanded) args = args.skip(1).toList();
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/verify.dart [--mod] PACK [REPLAY ...]',
    );
    exitCode = 64;
    return;
  }

  try {
    final source = File(args.first);
    if (source.lengthSync() > 50 * 1024 * 1024) {
      throw const FormatException('Pack size limit');
    }
    if (expanded && source.uri.pathSegments.last != 'harbor.kpack') {
      throw const FormatException('Expected harbor.kpack for --mod');
    }
    final pack = expanded
        ? expandedCatalog(directory: source.parent.path)
        : KPack.decode(source.readAsBytesSync());
    stdout.writeln(canonicalJson(pack.manifest));
    final issues = const CardLinter().check(pack.rules);
    stdout.writeln(
      '${pack.rules.factions.length} factions, ${pack.rules.cards.length} cards, ${issues.length} diagnostics',
    );
    for (final issue in issues) {
      stdout.writeln(issue);
    }

    var actions = 0;
    for (final path in args.skip(1)) {
      final file = File(path);
      if (file.lengthSync() > 3 * 1024 * 1024) {
        throw FormatException('Replay size limit: $path');
      }
      final log = MatchLog.decode(file.readAsStringSync());
      final replay = ReplayTimeline.verify(pack, log);
      if (replay.winner == null) {
        throw FormatException('Unfinished game: $path');
      }
      actions += log.actions.length;
      stdout.writeln(
        '$path ${replay.winner!.name} ${replay.turns} turns ${log.actions.length} actions ${log.finalHash}',
      );
    }
    if (args.length > 1) {
      stdout.writeln('Verified ${args.length - 1} replays, $actions actions');
    }
  } catch (error) {
    stderr.writeln('Verification failed: $error');
    exitCode = 1;
  }
}
