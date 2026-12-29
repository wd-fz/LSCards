import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../deck/deck.dart';
import '../../network/lan.dart';
import '../../network/room_client.dart';
import '../../network/room_protocol.dart';
import '../../state/desk.dart';
import '../../state/friend_vault.dart';
import '../../state/match_controller.dart';
import '../../state/session.dart';
import '../../state/store.dart';
import '../battle/replay.dart';
import '../battle/report.dart';
import '../battle/screen.dart';
import '../battle/status.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../cards/card_trail.dart';
import '../history.dart';
import '../setup.dart';
import '../share.dart';
import '../style.dart';
import '../words.dart';

part 'lobby.dart';
part 'records.dart';

class _CodeFormat extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.toUpperCase();
    final link = RegExp(r'JOIN=([A-Z0-9-]{10,11})').firstMatch(raw);
    final clean = (link?.group(1) ?? raw).replaceAll(RegExp(r'[\s-]'), '');
    final value = clean.length <= 5
        ? clean
        : '${clean.substring(0, 5)}-${clean.substring(5)}';
    final start = newValue.selection.extentOffset.clamp(0, raw.length);
    final n = raw.substring(0, start).replaceAll(RegExp(r'[\s-]'), '').length;
    final cursor = link != null
        ? value.length
        : (n + (n > 5 ? 1 : 0)).clamp(0, value.length);
    return TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}

class FriendHub extends ConsumerStatefulWidget {
  const FriendHub({super.key});
  @override
  ConsumerState<FriendHub> createState() => _FriendHubState();
}

class _FriendHubState extends ConsumerState<FriendHub> {
  final _code = TextEditingController();
  final _address = TextEditingController();
  late final Desk _desk;
  late final FriendVault _vault;
  List<LanListing> _nearby = [];
  List<RoomTicket> _tickets = [];
  bool _lan = false, _busy = false, _searching = false;
  Timer? _scan;
  String? _warning;

  @override
  void initState() {
    super.initState();
    final fragment = Uri.base.fragment;
    if (fragment.startsWith('join=')) {
      try {
        _code.text = displayCode(invitation(fragment.substring(5)));
      } on FormatException {
        _warning = 'room.badCode';
      }
    }
    _desk = ref.read(deskProvider);
    _vault = FriendVault(
      ModStore.scope(ref.read(resourcesProvider).store, _desk.slot),
      _desk.pack,
    );
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _scan?.cancel();
    _code.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final list = await _vault.tickets();
      if (mounted) setState(() => _tickets = list);
    } catch (_) {
      if (mounted) setState(() => _warning = 'room.noStorage');
    }
  }

  void _mode(bool local) {
    _scan?.cancel();
    setState(() {
      _lan = local;
      _warning = null;
    });
    if (local) {
      unawaited(_discover());
      _scan = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!_busy && ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_discover(quiet: true));
        }
      });
    }
  }

  Future<void> _discover({bool quiet = false}) async {
    if (_searching || !lanAvailable) return;
    if (!quiet) setState(() => _searching = true);
    List<LanListing> rooms;
    try {
      rooms = await discoverRooms();
    } catch (_) {
      rooms = [];
    }
    if (mounted) {
      setState(() {
        _nearby = rooms;
        _searching = false;
      });
    }
  }

  Future<void> _enter(
    Admission op, {
    RoomTicket? saved,
    LanListing? room,
  }) async {
    if (_busy) return;
    if (op != Admission.resume && _desk.playable.isEmpty) {
      notice(context, context.tr('noDeck'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _warning = null;
    });
    LanHost? server;
    RoomClient? client;
    try {
      final RoomTicket ticket;
      if (saved != null) {
        ticket = saved;
      } else if (op == Admission.create) {
        if (lanAvailable && _lan) server = await LanHost.start(_desk.pack);
        ticket = server?.ticket ?? RoomTicket.fresh(newInvitation());
      } else {
        final code = invitation(room?.code ?? _code.text);
        final addr = _lan ? lanAddress(room?.address ?? _address.text) : null;
        ticket =
            _tickets
                .where((t) => t.code == code && t.address == addr)
                .firstOrNull ??
            RoomTicket.fresh(code, address: addr);
      }
      if (!mounted) return;
      client = RoomClient(_desk.pack, _vault, ticket, op);
      final leave = await push<bool>(
        context,
        _Room(desk: _desk, room: client, server: server),
      );
      await client.close(
        leave: leave == true || client.session?.finished == true,
      );
      if (mounted) _code.clear();
    } on FormatException catch (e) {
      if (mounted) {
        setState(
          () => _warning = e.message == 'address'
              ? 'room.badAddress'
              : 'room.badCode',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _warning = _lan ? 'room.noLan' : 'room.noNetwork');
      }
    } finally {
      await client?.close();
      await server?.close();
      if (mounted) {
        await _refresh();
        if (mounted) {
          setState(() => _busy = false);
          if (_lan) unawaited(_discover());
        }
      }
    }
  }

  Future<void> _forget(RoomTicket ticket) async {
    if (await ask(
      context,
      context.tr('room.forget'),
      context.tr('room.forgetBody'),
    )) {
      try {
        await _vault.remember(ticket, forget: true);
        await _refresh();
      } catch (_) {
        if (mounted) notice(context, context.tr('room.noStorage'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    var complete = false;
    try {
      invitation(_code.text);
      complete = true;
    } on FormatException {
      complete = false;
    }
    final usable = _tickets.where((t) => t.local == _lan);
    final pack = _desk.pack;
    return FieldPage(
      title: context.tr('room.title'),
      subtitle: 'MULTIPLAYER',
      actions: [
        TextButton.icon(
          key: const ValueKey('friend-history'),
          onPressed: () =>
              push<void>(context, const BattleHistory(online: true)),
          icon: const Icon(Icons.history_rounded),
          label: Text(context.tr('room.records')),
        ),
      ],
      body: _Body(
        children: [
          if (lanAvailable) ...[
            ChoiceStrip<bool>(
              values: const [false, true],
              selected: _lan,
              label: (local) => context.tr(local ? 'room.lan' : 'room.net'),
              icon: (local) =>
                  local ? Icons.wifi_rounded : Icons.public_rounded,
              onChanged: _mode,
            ),
            const SizedBox(height: 16),
          ],
          _Columns(
            left: _Panel(
              backdrop: CardArt(
                bytes: pack.artwork(pack.id),
                look: pack.style(pack.id),
                kind: CardKind.headquarters,
                tint: Tone.mint,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        _lan ? Icons.wifi_rounded : Icons.public_rounded,
                        size: 25,
                        color: Tone.gold,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.tr(_lan ? 'room.lanTitle' : 'room.netTitle'),
                          style: heading(20),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr(_lan ? 'room.nearby' : 'room.remote'),
                    style: _copy.copyWith(color: Tone.paper),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const CommandMark(size: 24, color: Tone.mint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          pack.name(pack.id),
                          style: heading(15),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(context.tr('ui.details')),
                    children: [
                      SelectableText(pack.networkRulesHash, style: _copy),
                    ],
                  ),
                  Text(
                    context.tr('room.private'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Tone.secondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const ValueKey('friend-create'),
                    onPressed: _busy ? null : () => _enter(Admission.create),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.tr('room.create')),
                  ),
                ],
              ),
            ),
            right: _Panel(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.tr('room.joinHead'), style: heading(19)),
                  if (!_lan) ...[
                    const SizedBox(height: 8),
                    Text(context.tr('room.input'), style: _copy),
                  ],
                  const SizedBox(height: 16),
                  if (_lan) ...[
                    TextField(
                      key: const ValueKey('friend-address'),
                      controller: _address,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        errorText: _warning == 'room.badAddress'
                            ? context.tr('room.badAddress')
                            : null,
                        labelText: context.tr('room.address'),
                        hintText: context.tr('room.addressHint'),
                      ),
                    ),
                    const SizedBox(height: 13),
                  ],
                  TextField(
                    key: const ValueKey('friend-code'),
                    controller: _code,
                    inputFormatters: [_CodeFormat()],
                    onChanged: (_) => setState(() => _warning = null),
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 24,
                    style: heading(17, spacing: 2.4),
                    decoration: InputDecoration(
                      errorText: _warning == 'room.badCode'
                          ? context.tr('room.badCode')
                          : null,
                      labelText: context.tr('room.code'),
                      counterText: '',
                      hintText: 'XXXXX-XXXXX',
                      prefixIcon: const Icon(Icons.key_rounded),
                    ),
                    onSubmitted: (_) => _enter(Admission.join),
                  ),
                  const SizedBox(height: 16),
                  if (complete)
                    FilledButton.icon(
                      key: const ValueKey('friend-join'),
                      onPressed: _busy ? null : () => _enter(Admission.join),
                      icon: const Icon(Icons.login_rounded),
                      label: Text(context.tr('room.join')),
                    )
                  else
                    OutlinedButton.icon(
                      key: const ValueKey('friend-join'),
                      onPressed: _busy ? null : () => _enter(Admission.join),
                      icon: const Icon(Icons.login_rounded),
                      label: Text(context.tr('room.join')),
                    ),
                ],
              ),
            ),
          ),
          if (_warning != null &&
              _warning != "room.badCode" &&
              _warning != "room.badAddress")
            _Note(context.tr(_warning!), color: Tone.red),
          if (_lan) ...[
            _Section(
              context.tr('room.broadcast'),
              action: IconButton(
                tooltip: context.tr('room.refresh'),
                onPressed: _searching ? null : _discover,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ),
            if (_nearby.isEmpty)
              Text(
                context.tr(_searching ? 'room.searching' : 'room.noRooms'),
                style: _copy,
              ),
            for (final room in _nearby)
              _RowCard(
                icon: Icons.wifi_rounded,
                title: displayCode(room.code),
                detail: room.address,
                action: TextButton(
                  key: ValueKey('lan-join-${room.address}'),
                  onPressed: _busy || room.rules != pack.networkRulesHash
                      ? null
                      : () => _enter(Admission.join, room: room),
                  child: Text(
                    context.tr(
                      room.rules == pack.networkRulesHash
                          ? 'room.join'
                          : 'room.incompatible',
                    ),
                  ),
                ),
              ),
          ],
          if (usable.isNotEmpty) ...[
            _Section(context.tr('room.tickets')),
            for (final ticket in usable)
              _RowCard(
                icon: Icons.restore_rounded,
                title: displayCode(ticket.code),
                detail:
                    ticket.address ??
                    context.tr(
                      'room.yourSeat',
                      context.tr('player.${ticket.seat!.name}'),
                    ),
                onTap: _busy
                    ? null
                    : () => _enter(Admission.resume, saved: ticket),
                action: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      key: ValueKey('friend-resume-${ticket.code}'),
                      onPressed: _busy
                          ? null
                          : () => _enter(Admission.resume, saved: ticket),
                      child: Text(context.tr('room.resume')),
                    ),
                    IconButton(
                      tooltip: context.tr('room.forget'),
                      onPressed: () => _forget(ticket),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Tone.dim,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

const _copy = TextStyle(color: Tone.secondary, height: 1.65, fontSize: 14);

class _Body extends StatelessWidget {
  const _Body({required this.children, this.width = 900});
  final List<Widget> children;
  final double width;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final inset = c.maxWidth < 580 ? 14.0 : 26.0;
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: inset,
          vertical: c.maxHeight < 550 ? 12 : 26,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: children,
            ),
          ),
        ),
      );
    },
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.backdrop});
  final Widget child;
  final Widget? backdrop;
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Tone.panel,
      borderRadius: corners,
      border: Border.all(color: Tone.stroke),
    ),
    child: Stack(
      children: [
        if (backdrop != null) ...[
          Positioned.fill(child: backdrop!),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xed0a1d20),
                    Color(0xb7112021),
                    Color(0x7810272a),
                  ],
                ),
              ),
            ),
          ),
        ],
        Padding(
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width < 580 ? 16 : 23,
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ],
    ),
  );
}

class _Columns extends StatelessWidget {
  const _Columns({required this.left, required this.right});
  final Widget left, right;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 640
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: 12), right],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: left),
                const SizedBox(width: 16),
                Expanded(child: right),
              ],
            ),
          ),
  );
}

class _Note extends StatelessWidget {
  const _Note(
    this.text, {
    this.color = Tone.secondary,
    this.icon = Icons.info_outline,
  });
  final String text;
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(text, style: _copy.copyWith(color: color, fontSize: 13)),
        ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: heading(15, color: Tone.gold)),
        ),
        ?action,
      ],
    ),
  );
}

class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.action,
    this.onTap,
    this.cards,
    this.tint = Tone.mint,
  });
  final IconData icon;
  final Color tint;
  final String title, detail;
  final Widget action;
  final Widget? cards;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Material(
      color: Tone.panel,
      borderRadius: corners,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Icon(icon, color: tint),
        horizontalTitleGap: 10,
        title: Text(
          title,
          style: heading(15),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              detail,
              style: const TextStyle(color: Tone.secondary, fontSize: 13),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            ?cards,
          ],
        ),
        trailing: action,
        onTap: onTap,
      ),
    ),
  );
}
