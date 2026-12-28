part of 'workshop.dart';

extension _WorkspaceActions on _WorkshopState {
  bool _valid() {
    if (!_bench.diagnostics.any((d) => d.isError)) return true;
    _showIssues();
    return false;
  }

  KPack _candidate() => _bench.dirty ? _bench.apply(description) : pack;

  Future<bool> _persist(KPack next) async {
    final desk = ref.read(deskProvider.notifier);
    final previous = _entry;
    if (previous != null &&
        !await allowRuleChange(context, desk, previous, pack, next)) {
      return false;
    }
    if (!mounted) return false;
    final saved = previous == null
        ? await desk.addMod(next)
        : await desk.saveMod(previous, next);
    _entry = saved;
    if (mounted) widget.onSaved(saved, next);
    return mounted;
  }

  Future<void> _save() async {
    if (!_valid()) return;
    await _run('editor.packFail', () async {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final next = _candidate();
      if (!await _persist(next) || !mounted) return;
      _replace(Workbench.open(next, _bench.id), reset: false);
      notice(context, context.tr('editor.saved'));
    });
  }

  Future<void> _lab() async {
    if (!_valid()) return;
    await _run('editor.packFail', () async {
      final source = _candidate();
      final cards = source.rules.cards;
      // A change of kind may invalidate a previously selected companion.
      if ([
            _labSetup.support,
            _labSetup.enemy,
          ].any((id) => id != null && cards[id]?.kind.isUnit != true) ||
          cards[_labSetup.sparringCard]?.kind == CardKind.headquarters) {
        _labSetup = const TrialSetup();
      }
      final board = trialBoard(
        source,
        _bench.id,
        builtInPack,
        setup: _labSetup,
      );
      await showDialog<void>(
        context: context,
        builder: (_) => RuleLabDialog(
          source: source,
          testId: _bench.id,
          board: board,
          onConfigure: (setup) => _labSetup = setup,
          fallback: builtInPack,
        ),
      );
    });
  }

  Future<void> _trial() async {
    if (!_valid()) return;
    await _run('editor.packFail', () async {
      final trial = sandbox(_candidate(), _bench.id, builtInPack);
      await push<bool>(
        context,
        BattleScreen(session: trial.session, pack: trial.pack),
      );
    });
  }

  Future<void> _pickArt() => _run('editor.imageBad', () async {
    final bytes = await files.pick(WorkshopFile.artwork);
    if (bytes == null || !mounted) return;
    await validateArtwork(bytes);
    if (mounted) _update(draft.useImage(bytes));
  });

  Future<void> _exportPack() async {
    if (!_valid()) return;
    await _run('editor.fileFail', () async {
      final file = '${pack.id}.kpack';
      final target = files;
      final bytes = await data.repository.encode(_candidate());
      if (!mounted) return;
      final saved = await target.save(file, bytes);
      if (saved && mounted) {
        notice(context, context.tr('editor.exported', file));
      }
    });
  }

  Future<void> _share(bool toFile) async {
    if (!_valid()) return;
    await _run('editor.fileFail', () async {
      final code = draft.share(pack, builtInPack);
      if (toFile) {
        final file = '${_bench.id}.lscard';
        final saved = await files.save(file, utf8.encode(code));
        if (saved && mounted) {
          notice(context, context.tr('editor.exported', file));
        }
      } else {
        await shareText(
          context,
          context.tr('editor.code'),
          context.tr('editor.shareHint'),
          code,
        );
      }
    });
  }

  Future<void> _importCard(bool fromFile) async {
    if (!await _allowDiscard() || !mounted) return;
    await _run('editor.cardBad', () async {
      String? code;
      if (fromFile) {
        final bytes = await files.pick(WorkshopFile.card);
        if (bytes != null) code = utf8.decode(bytes);
      } else {
        code = await receiveText(
          context,
          context.tr('editor.importCard'),
          context.tr('editor.codeHint'),
        );
      }
      if (code == null || !mounted) return;
      var next = CardDraft.fromCode(code, pack: pack, base: builtInPack);
      if (next.image != null) await validateArtwork(next.image!);
      if (!mounted) return;
      final existing = pack.rules.cards[next.card.id];
      final conflict = pack.occupiedIds.contains(next.card.id);
      // Headquarters are named by factions and cannot silently be redirected.
      if (next.card.kind == CardKind.headquarters) {
        if (existing?.kind != CardKind.headquarters ||
            existing?.faction != next.card.faction) {
          throw const FormatException('Unassigned HQ');
        }
        final bench = Workbench.open(pack, next.card.id)..change(next);
        _replace(bench);
        notice(context, context.tr('editor.imported'));
        return;
      }
      final missing = !pack.rules.factions.containsKey(next.card.faction);
      final faction = missing
          ? _faction ?? pack.rules.mainFactions.first.id
          : next.card.faction;
      final originalRarity = next.card.rarity;
      next = next.forFaction(pack, faction);
      if (conflict) {
        next = next.copyWith(
          card: next.card.copyWith(id: CardDraft.freeId(pack)),
        );
      }
      _replace(Workbench.newCard(pack, next));
      final changes = [
        if (missing) context.tr('mod.assigned', pack.name(faction)),
        if (originalRarity != next.card.rarity) context.tr('mod.demote'),
        if (conflict) context.tr('editor.sameId'),
      ];
      notice(
        context,
        changes.isEmpty ? context.tr('editor.imported') : changes.join(' '),
      );
    });
  }

  Future<void> _delete() async {
    final id = _bench.source;
    if (id == null) return;
    if (!await ask(
          context,
          context.tr('editor.deleteCard'),
          context.tr('editor.deleteConfirm', pack.name(id)),
          confirm: context.tr('delete'),
        ) ||
        !mounted) {
      return;
    }
    await _run('editor.inUse', () async {
      final next = pack.withoutCard(id);
      if (!await _persist(next) || !mounted) return;
      _replace(_initial(next));
      notice(context, context.tr('editor.saved'));
    });
  }
}
