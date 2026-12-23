import '../core/actions/action.dart';
import '../core/engine/codec.dart';
import '../core/models/types.dart';

const protocolVersion = 1;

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
    required this.matchId,
    required this.rulesHash,
    required this.cosmeticHash,
    required this.stateHash,
  });

  final int version;
  final String matchId, rulesHash, cosmeticHash, stateHash;

  Handshake compare(MatchHello peer) {
    if (version != peer.version) return Handshake.wrongProtocol;
    if (matchId != peer.matchId) return Handshake.wrongMatch;
    if (rulesHash != peer.rulesHash) return Handshake.wrongRules;
    if (stateHash != peer.stateHash) return Handshake.desynchronized;
    return cosmeticHash == peer.cosmeticHash
        ? Handshake.compatible
        : Handshake.appearanceDiffers;
  }

  factory MatchHello.fromJson(Json json) => MatchHello(
    version: json['protocol'] as int,
    matchId: json['matchId'] as String,
    rulesHash: json['rulesHash'] as String,
    cosmeticHash: json['cosmeticHash'] as String,
    stateHash: json['stateHash'] as String,
  );

  Json toJson() => {
    'protocol': version,
    'matchId': matchId,
    'rulesHash': rulesHash,
    'cosmeticHash': cosmeticHash,
    'stateHash': stateHash,
  };
}
