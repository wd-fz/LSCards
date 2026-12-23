part of 'workshop.dart';

extension _WorkspaceActions on _WorkshopState {
  bool _valid() {
    if (!_bench.diagnostics.any((d) => d.isError)) return true;
    _showIssues();
    return false;
  }

  KPack _candidate() => _bench.dirty ? _bench.apply(description) : pack;

  Future<void> _save() async {
    if (!_valid()) return;
    await _run('editor.packFail', () async {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final next = _candidate();
      await ref.read(deskProvider.notifier).activate(next);
      if (!mounted) return;
      _replace(Workbench.open(next, _bench.id), reset: false);
      notice(context, context.tr('editor.saved'));
    });
  }

  Future<void> _trial() async {
    if (!_valid()) return;
    await _run('editor.packFail', () async {
      final trial = sandbox(_candidate(), _bench.id, data.base);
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

  Future<void> _importPack() async {
    if (!await _allowDiscard() || !mounted) return;
    await _run('editor.packBad', () async {
      final bytes = await files.pick(WorkshopFile.pack);
      if (bytes == null || !mounted) return;
      final next = await data.repository.decode(bytes);
      if (!mounted) return;
      final yes = await ask(
        context,
        context.tr('editor.openPack'),
        context.tr(
          'editor.openBody',
          next.name(next.id),
          next.rules.cards.length,
        ),
        confirm: context.tr('editor.replace'),
      );
      if (!mounted || !yes) return;
      await ref.read(deskProvider.notifier).activate(next);
      if (!mounted) return;
      _replace(_initial(next));
      notice(context, context.tr('editor.saved'));
    });
  }

  Future<void> _reset() async {
    if (!await _allowDiscard() || !mounted) return;
    if (!await ask(
          context,
          context.tr('editor.useBuiltIn'),
          context.tr('editor.resetBody'),
        ) ||
        !mounted) {
      return;
    }
    await _run('editor.packFail', () async {
      await ref.read(deskProvider.notifier).activate(null);
      if (mounted) {
        _replace(_initial(data.base));
        notice(context, context.tr('editor.importedBase'));
      }
    });
  }

  Future<void> _share(bool toFile) async {
    if (!_valid()) return;
    await _run('editor.fileFail', () async {
      final code = draft.share(pack, data.base);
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
      var next = CardDraft.fromCode(code, pack: pack);
      if (next.image != null) await validateArtwork(next.image!);
      if (!mounted) return;
      final existing = pack.rules.cards[next.card.id];
      final conflict = existing != null;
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
      if (conflict) {
        next = next.copyWith(
          card: next.card.copyWith(id: CardDraft.freeId(pack)),
        );
      }
      _replace(Workbench.newCard(pack, next));
      notice(
        context,
        context.tr(conflict ? 'editor.sameId' : 'editor.imported'),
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
      await ref.read(deskProvider.notifier).activate(next);
      if (!mounted) return;
      _replace(_initial(next));
      notice(context, context.tr('editor.saved'));
    });
  }
}
