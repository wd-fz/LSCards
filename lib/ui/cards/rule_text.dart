import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../words.dart';

final _terms = Expando<Expando<RegExp>>();

// Match complete, localized terms with the longest label first. Artwork,
// authored descriptions, search text and exported mod JSON stay plain text.
RegExp _pattern(BuildContext context, Map<String, ScriptKeyword> library) {
  final labels =
      {
          for (final trait in Trait.values) context.tr('trait.${trait.name}'),
          context.tr('trait.exile'),
          for (final k in library.values) k.name,
          for (final trigger in Trigger.values)
            context.tr('trigger.${trigger.name}'),
          for (final effect in const [
            EffectType.suppress,
            EffectType.pin,
            EffectType.immunity,
            EffectType.link,
            EffectType.intel,
            EffectType.convert,
            EffectType.retreat,
          ])
            context.tr('effect.${effect.name}'),
        }.where((s) => s.trim().isNotEmpty).toList()
        ..sort((a, b) => b.length.compareTo(a.length));
  final stacked = {
    for (final t in Trait.values)
      if (t.stacked) context.tr('trait.${t.name}'),
    for (final k in library.values)
      if (k.numbered) k.name,
  };
  return RegExp(
    [
      for (final label in stacked)
        if (label.isNotEmpty) RegExp.escape(label) + r'[ \u00A0]*[0-9]+',
      ...labels.map(RegExp.escape),
    ].join('|'),
  );
}

Text cardRules(
  BuildContext context,
  String text, {
  required TextStyle style,
  Map<String, ScriptKeyword>? library,
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
}) {
  final words = Words.of(context);
  final definitions = library ?? words.pack.rules.keywords;
  final cache = _terms[words] ??= Expando<RegExp>();
  final terms = cache[definitions] ??= _pattern(context, definitions);
  final spans = <InlineSpan>[];
  var offset = 0;
  for (final match in terms.allMatches(text)) {
    if (offset < match.start) {
      spans.add(TextSpan(text: text.substring(offset, match.start)));
    }
    spans.add(
      TextSpan(
        text: match[0],
        style: const TextStyle(
          fontFamily: 'HarborKeywords',
          fontFamilyFallback: ['HarborSans'],
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    offset = match.end;
  }
  if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
  return Text.rich(
    TextSpan(children: spans),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
  );
}
