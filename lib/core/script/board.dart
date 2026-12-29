import '../engine/credits.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/budget.dart';
import 'language.dart';

typedef ScriptLog = void Function(int offset, String operation, Object? value);

/// Read-only environment used by legal target checks, cost, entry previews,
/// damage modifiers and event guards. Only the action transaction adds writes.
class ScriptBoard implements ScriptHost {
  ScriptBoard({
    required this.rules,
    required this.card,
    required this.side,
    required this.event,
    required this.budget,
    this.state,
    this.formation,
    this.self,
    this.target,
    this.source,
    this.played,
    this.value = 0,
    this.level = 1,
    this.depth = 0,
    this.order = false,
    this.pending = 0,
    this.log,
  });

  final RuleBook? rules;
  final CardDef card;
  final Side side;
  final String event;
  final ExecutionBudget budget;
  final MatchState Function()? state;
  final Iterable<Piece>? formation;
  final Piece? self, source, target;
  final CardDef? played;
  final int value, level, depth, pending;
  final bool order;
  final ScriptLog? log;
  int offset = 0;
  MatchState? get snapshot => state?.call();
  Iterable<Piece> get _board => formation ?? snapshot!.pieces;

  // Read-only projections (notably hand pricing) remain valid for the final
  // frame, a saved result and the last replay position. Only action hosts stop.
  @override
  bool get stopped => false;
  @override
  void step(int offset) {
    this.offset = offset;
    budget.spend(depth);
  }

  @override
  void note(int offset, String operation, Object? result) =>
      log?.call(offset, operation, result);

  bool _readable(Piece? p) =>
      p != null &&
      !p.masked &&
      !(p.has(Trait.covert) && (order || p.owner != side));

  Piece? current(Piece? p) {
    if (p == null) return null;
    final now = _board.where((u) => u.uid == p.uid).firstOrNull;
    return _readable(now) ? now : null;
  }

  Piece? _subject(Object? ref) {
    if (ref is! Piece || !_readable(ref)) return null;
    // Preserve the last known statistics of a dead source for death events,
    // but never expose an existing unit which is now concealed.
    final now = _board.where((u) => u.uid == ref.uid).firstOrNull;
    return now == null ? ref : (_readable(now) ? now : null);
  }

  CardDef? _card(Piece? ref) {
    if (ref == null) return null;
    if (ref.cardId == card.id) return card;
    return rules?.resolve(ref.cardId);
  }

  Piece? _hq(Side owner) => _board
      .where(
        (p) =>
            p.owner == owner &&
            _readable(p) &&
            _card(p)?.kind == CardKind.headquarters,
      )
      .firstOrNull;
  List<Piece> _units([Side? owner]) => [
    for (final p in _board)
      if ((owner == null || p.owner == owner) &&
          _readable(p) &&
          (_card(p)?.kind.isUnit ?? rules == null))
        p,
  ];

  @override
  Object? read(String name) {
    final known =
        played?.kind != CardKind.counter &&
        played?.traits.contains(Trait.covert) != true;
    return switch (name) {
      'none' => null,
      'me' => side,
      'foe' => side.other,
      'active' => snapshot?.active ?? side,
      'self' => _subject(self),
      'source' => _subject(source),
      'target' => _subject(target),
      'allies' => _units(side),
      'others' => _units(side).where((p) => p.uid != self?.uid).toList(),
      'enemies' => _units(side.other),
      'board' => _units(),
      'hq' => _hq(side),
      'enemyHQ' => _hq(side.other),
      'turn' => snapshot?.turn ?? 0,
      'level' => level,
      'value' => value,
      'cardId' => RuleBook.printId(card.id),
      'playedId' => known && played != null ? RuleBook.printId(played!.id) : '',
      'playedKind' => known ? played?.kind.name ?? '' : '',
      'event' => event,
      _ => throw const Exhausted('script.name'),
    };
  }

  @override
  Object? property(Object? subject, String name) {
    if (subject is Side) {
      final p = snapshot?.player(subject);
      return switch (name) {
        'other' => subject.other,
        'units' => _units(subject),
        'hq' => _hq(subject),
        'front' =>
          snapshot?.front == subject ||
              (formation?.any(
                    (u) => u.lane == Lane.front && u.owner == subject,
                  ) ??
                  false),
        'nation' => p?.faction ?? '',
        'credits' =>
          p == null
              ? 0
              : subject == side
              ? p.credits
              : CreditBalance(
                  p,
                  rules!,
                  pending: snapshot?.active == subject ? pending : 0,
                ).visible,
        'slots' => p?.capacity ?? 0,
        'handSize' => p?.handSize ?? 0,
        'deckSize' => p?.deck.length ?? 0,
        'losses' => p?.count('casualties') ?? 0,
        'lostSlots' => p?.count('lost') ?? 0,
        _ => throw const Exhausted('script.property'),
      };
    }
    final p = _subject(subject);
    final c = _card(p);
    return switch (name) {
      'uid' => p?.uid ?? 0,
      'slot' => p?.slot ?? -1,
      'owner' => p?.owner ?? side,
      'alive' => p != null && current(p) != null && p.health > 0,
      'defense' || 'health' => p?.health ?? 0,
      'maxDefense' => p?.maxHealth ?? 0,
      'attack' => p?.attack ?? 0,
      'armor' => p?.armor ?? 0,
      'cost' => c?.cost ?? 0,
      'operation' => c?.operation ?? 0,
      'id' => c == null ? '' : RuleBook.printId(c.id),
      'nation' => c?.faction ?? '',
      'kind' => c?.kind.name ?? '',
      'hq' => c?.kind == CardKind.headquarters,
      'air' => c?.kind.isAir ?? false,
      'ground' => c?.kind.isGround ?? false,
      'front' => p?.lane == Lane.front,
      'fresh' => p?.fresh ?? false,
      'suppressed' => p?.suppressed ?? false,
      'immune' => p?.immune ?? false,
      'pinned' => p?.pinned ?? false,
      'wounded' => p != null && p.health < p.maxHealth,
      _ => throw const Exhausted('script.property'),
    };
  }

  int counter(Object? owner, String id) => owner is Side
      ? snapshot?.player(owner).marks(id) ?? 0
      : _subject(owner)?.mark('mod:$id') ?? 0;

  @override
  Object? call(String name, List<Object?> args) {
    final one = args.firstOrNull;
    final key = args.length > 1 && args[1] is String ? args[1] as String : '';
    switch (name) {
      case 'get':
        return counter(one, key);
      case 'has':
        return (_subject(one)?.stacks(key) ?? 0) > 0;
      case 'stacks':
        return _subject(one)?.stacks(key) ?? 0;
      case 'count':
        return (one as List<Piece>)
            .where((u) => (_subject(u)?.stacks(key) ?? 0) > 0)
            .length;
      case 'adjacent':
        final a = _subject(one), b = _subject(args[1]);
        return a != null && b != null && a.adjacent(b);
      case 'neighbors':
        final p = _subject(one);
        return p == null
            ? <Piece>[]
            : _units(p.owner).where(p.adjacent).toList();
      default:
        throw const Exhausted('script.readOnly');
    }
  }

  @override
  bool equal(Object? left, Object? right) =>
      left is Piece && right is Piece ? left.uid == right.uid : left == right;
}

/// Failed read-only projections must not crash the deck browser or AI.
/// Real actions use the transaction's budget and report the exact failing line.
int scriptQuery(
  CardScript code,
  ScriptBoard host,
  int fallback, {
  bool strict = false,
}) {
  for (final h in code.handlers) {
    if (h.event != host.event) continue;
    try {
      if (code.accepts(h, host)) return code.run(h, host) as int;
    } on Exhausted catch (error) {
      host.note(host.offset, 'error', error.code);
      if (strict) rethrow;
    }
  }
  return fallback;
}

int entryDefense(
  Iterable<Piece> field,
  Side side,
  CardDef card, {
  RuleBook? rules,
  ExecutionBudget? budget,
  int depth = 0,
  ScriptLog? Function(BoundScript)? logger,
  String? only,
  Piece? existing,
}) {
  if (!card.kind.isUnit) return 0;
  final levels = existing?.keywordLevels ?? card.keywordLevels;
  if (levels.isEmpty && !card.program.handles('entry')) return 0;
  final codes =
      rules?.programs(card, levels: levels) ??
      <BoundScript>[
        if (card.resistance > 0)
          (
            keyword: 'resistance',
            level: card.resistance,
            code: ScriptKeyword.resistance.program,
          ),
        if (card.script.isNotEmpty) (keyword: '', level: 1, code: card.program),
      ];
  var result = 0;
  for (final binding in codes) {
    if (only != null && binding.keyword != only ||
        !binding.code.handles('entry')) {
      continue;
    }
    final historic = identical(binding.code, ScriptKeyword.resistance.program);
    final host = ScriptBoard(
      rules: rules,
      card: card,
      side: side,
      event: 'entry',
      // Original resistance never spent an extra action budget on a query.
      budget: historic || budget == null
          ? ExecutionBudget(maxDepth: 24, steps: 1024)
          : budget,
      depth: historic ? 0 : depth,
      formation: field,
      self: existing ?? Piece.deploy(-1, side, card, -1),
      level: binding.level,
      value: result,
      log: logger?.call(binding),
    );
    final change = scriptQuery(binding.code, host, 0, strict: budget != null);
    result = (result + change).clamp(-999, 999);
  }
  return result;
}

bool acceptsScriptTarget(
  RuleBook rules,
  MatchState state,
  CardDef card,
  Piece target,
) {
  if (card.program.target == null) return true;
  if (target.masked ||
      (target.owner != state.active || card.kind == CardKind.order) &&
          target.has(Trait.covert)) {
    return false;
  }
  if (!card.program.filtered) return true;
  try {
    return card.program.matchesTarget(
      ScriptBoard(
        rules: rules,
        card: card,
        side: state.active,
        event: 'target',
        target: target,
        state: () => state,
        order: card.kind == CardKind.order,
        budget: ExecutionBudget(maxDepth: 24, steps: 512),
      ),
    );
  } on Exhausted {
    return false;
  }
}

int scriptedPrice(
  RuleBook rules,
  MatchState state,
  Side side,
  CardDef card,
  int cost, {
  ExecutionBudget? budget,
  ScriptLog? Function(BoundScript)? logger,
}) {
  if (!rules.scriptedEvents.contains('price') ||
      card.kind == CardKind.counter) {
    return cost;
  }
  final work = budget ?? ExecutionBudget(maxDepth: 24, steps: 1024);
  var price = cost;
  for (final binding in rules.programs(card)) {
    if (!binding.code.handles('price')) continue;
    final host = ScriptBoard(
      rules: rules,
      card: card,
      side: side,
      event: 'price',
      level: binding.level,
      value: price,
      state: () => state,
      budget: work,
      log: logger?.call(binding),
    );
    price = scriptQuery(
      binding.code,
      host,
      price,
      strict: budget != null,
    ).clamp(0, creditLimit);
  }
  return price;
}
