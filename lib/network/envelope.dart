import '../core/actions/action.dart';
import '../core/engine/codec.dart';
import '../core/models/types.dart';

// Saved actions still use the same encoding. Live peers also have to
// agree on the engine rules, even when the content pack is unchanged.
const protocolVersion = 2;
const battleRulesRevision = 4;

final class ActionEnvelope {
  const ActionEnvelope({
    required this.matchId,
    required this.sequence,
    required this.playerId,
    required this.beforeHash,
    required this.action,
  });

  final String matchId, beforeHash;
  final int sequence;
  final Side playerId;
  final GameAction action;

  factory ActionEnvelope.fromJson(Json json) {
    if (json['protocol'] != protocolVersion) {
      throw const FormatException('Unsupported protocol');
    }
    return ActionEnvelope(
      matchId: json['matchId'] as String,
      sequence: json['sequence'] as int,
      playerId: Side.values.byName(json['playerId'] as String),
      beforeHash: json['beforeHash'] as String,
      action: GameAction.fromJson(asJson(json['action'])),
    );
  }

  Json toJson() => {
    'protocol': protocolVersion,
    'matchId': matchId,
    'sequence': sequence,
    'playerId': playerId.name,
    'beforeHash': beforeHash,
    'action': action.toJson(),
  };
}

enum Handshake {
  compatible,
  appearanceDiffers,
  wrongProtocol,
  wrongMatch,
  wrongRules,
  desynchronized,
}

final class MatchHello {
  const MatchHello({
    this.version = protocolVersion,
    this.rulesRevision = battleRulesRevision,
    required this.matchId,
    required this.rulesHash,
    required this.cosmeticHash,
    required this.stateHash,
  });

  final int version, rulesRevision;
  final String matchId, rulesHash, cosmeticHash, stateHash;

  Handshake compare(MatchHello peer) {
    if (version != peer.version) return Handshake.wrongProtocol;
    if (matchId != peer.matchId) return Handshake.wrongMatch;
    if (rulesRevision != peer.rulesRevision || rulesHash != peer.rulesHash) {
      return Handshake.wrongRules;
    }
    if (stateHash != peer.stateHash) return Handshake.desynchronized;
    return cosmeticHash == peer.cosmeticHash
        ? Handshake.compatible
        : Handshake.appearanceDiffers;
  }

  factory MatchHello.fromJson(Json json) => MatchHello(
    version: json['protocol'] as int,
    rulesRevision: json['rulesRevision'] as int? ?? 1,
    matchId: json['matchId'] as String,
    rulesHash: json['rulesHash'] as String,
    cosmeticHash: json['cosmeticHash'] as String,
    stateHash: json['stateHash'] as String,
  );

  Json toJson() => {
    'protocol': version,
    'rulesRevision': rulesRevision,
    'matchId': matchId,
    'rulesHash': rulesHash,
    'cosmeticHash': cosmeticHash,
    'stateHash': stateHash,
  };
}
