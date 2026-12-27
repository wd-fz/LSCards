import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../words.dart';

final _terms = Expando<RegExp>();

// Match complete, localized terms with the longest label first. Artwork,
// authored descriptions, search text and exported mod JSON stay plain text.
RegExp _pattern(BuildContext context) {
  final labels =
      {
          for (final trait in Trait.values) context.tr('trait.${trait.name}'),
          context.tr('trait.exile'),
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
  final stacked = Trait.values
      .where((t) => t.stacked)
      .map((t) => context.tr('trait.${t.name}'));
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
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
}) {
  final terms = _terms[Words.of(context)] ??= _pattern(context);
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
