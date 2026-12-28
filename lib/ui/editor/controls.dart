import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../style.dart';
import '../words.dart';

const gutter = SizedBox(height: 14);

class PickField<T> extends StatelessWidget {
  const PickField({
    super.key,
    required this.id,
    required this.label,
    required this.options,
    required this.value,
    required this.name,
    required this.onChanged,
    this.placeholder,
    this.enabled,
  });
  final String id, label;
  final T value;
  final List<T> options;
  final String Function(T) name;
  final ValueChanged<T> onChanged;
  final String? placeholder;
  final bool Function(T option)? enabled;

  @override
  Widget build(BuildContext context) {
    final valid = options.contains(value);
    return PopupMenuButton<int>(
      key: ValueKey(id),
      tooltip: label,
      enabled: options.isNotEmpty,
      onSelected: (i) => onChanged(options[i]),
      itemBuilder: (_) => [
        for (final (i, item) in options.indexed)
          PopupMenuItem(
            key: ValueKey('$id-$i'),
            enabled: enabled?.call(item) ?? true,
            value: i,
            child: Text(
              name(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: enabled?.call(item) == false
                    ? Tone.dim
                    : item == value
                    ? Tone.gold
                    : Tone.paper,
              ),
            ),
          ),
      ],
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                valid ? name(value) : placeholder ?? '—',
                style: TextStyle(
                  color: valid ? Tone.paper : Tone.dim,
                  fontSize: 14,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.unfold_more, size: 18, color: Tone.secondary),
          ],
        ),
      ),
    );
  }
}

/// Persist the selection and IME composing region while parent previews rebuild.
class BoundText extends StatefulWidget {
  const BoundText({
    super.key,
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
    this.lines = 1,
    this.hint,
    this.suffix,
    this.maxLength,
  });
  final Widget? suffix;
  final String id, label, value;
  final String? hint;
  final int lines;
  final int? maxLength;
  final ValueChanged<String> onChanged;
  @override
  State<BoundText> createState() => _BoundTextState();
}

class _BoundTextState extends State<BoundText> {
  late final _controller = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(BoundText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: ValueKey(widget.id),
    controller: _controller,
    maxLines: widget.lines,
    minLines: widget.lines == 1 ? 1 : 3,
    maxLength: widget.maxLength,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      labelText: widget.label,
      hintText: widget.hint,
      suffixIcon: widget.suffix,
      counterText: '',
    ),
  );
}

class StatField extends StatefulWidget {
  const StatField({
    super.key,
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
    this.signed = false,
  });
  final String id, label;
  final int value;
  final ValueChanged<int> onChanged;
  final bool signed;
  @override
  State<StatField> createState() => _StatFieldState();
}

class _StatFieldState extends State<StatField> {
  late final _controller = TextEditingController(text: '${widget.value}');
  @override
  void didUpdateWidget(StatField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        int.tryParse(_controller.text) != widget.value) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(
      labelText: widget.label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
    ),
    child: Row(
      children: [
        _step(-1, Icons.remove),
        Expanded(
          child: Focus(
            onFocusChange: (focused) {
              if (!focused && mounted) _controller.text = '${widget.value}';
            },
            child: TextField(
              key: ValueKey(widget.id),
              controller: _controller,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.numberWithOptions(
                signed: widget.signed,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(widget.signed ? r'^-?\d{0,3}$' : r'^\d{0,3}$'),
                ),
              ],
              style: figures(20),
              onChanged: (text) {
                final number = int.tryParse(text);
                if (number != null) widget.onChanged(number);
              },
              decoration: const InputDecoration.collapsed(hintText: '0'),
            ),
          ),
        ),
        _step(1, Icons.add),
      ],
    ),
  );

  Widget _step(int delta, IconData icon) {
    final next = widget.value + delta;
    return IconButton(
      key: ValueKey('${widget.id}-$delta'),
      icon: Icon(icon, size: 17),
      constraints: const BoxConstraints.tightFor(width: 31, height: 40),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: next < (widget.signed ? -999 : 0) || next > 999
          ? null
          : () => widget.onChanged(next),
    );
  }
}

class Pair extends StatelessWidget {
  const Pair(this.left, this.right, {super.key});
  final Widget left, right;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      if (c.maxWidth < 248) return Column(children: [left, gutter, right]);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      );
    },
  );
}

class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(color: Tone.secondary, fontSize: 12.5, height: 1.55),
  );
}

class BlockDialog extends StatelessWidget {
  const BlockDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.onApply,
    this.width = 475,
    this.applyId = 'apply-block',
    this.summary,
  });
  final String title;
  final List<Widget> fields;
  final VoidCallback? onApply;
  final double width;
  final String applyId;
  final String? summary;
  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Text(title, style: heading(18)),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in fields) ...[field, gutter],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (summary != null)
                  Expanded(
                    child: Tooltip(
                      message: summary!,
                      child: Text(
                        summary!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Tone.mint),
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('cancel')),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: ValueKey(applyId),
                  onPressed: onApply,
                  child: Text(context.tr('editor.apply')),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
