import '../pack/kpack.dart';
import 'room_protocol.dart';

const lanAvailable = false;

abstract interface class LanHost {
  static Future<LanHost> start(KPack pack) => throw UnsupportedError('LAN');
  RoomTicket get ticket;
  List<String> get addresses;
  bool get discoverable;
  Future<void> close();
}

typedef LanListing = ({String address, String code, String rules});
Future<List<LanListing>> discoverRooms() async => const [];
