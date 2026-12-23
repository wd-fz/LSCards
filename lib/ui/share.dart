import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'style.dart';
import 'words.dart';

Future<void> copyText(BuildContext context, String value) async {
  bool success = true;
  try {
    await Clipboard.setData(ClipboardData(text: value));
  } catch (_) {
    success = false;
  }
  if (context.mounted) {
    notice(context, context.tr(success ? 'copied' : 'copyFailed'));
  }
}

/// Show a short preview for a large code. The copy action always receives the
/// full payload, which is also available as a .lscard file for custom images.
Future<void> shareText(
  BuildContext context,
  String title,
  String hint,
  String value,
) async {
  final long = value.length > 65536;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(hint, style: const TextStyle(color: Tone.secondary)),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: Tone.deep,
                child: SelectableText(
                  long
                      ? '${value.substring(0, 160)}…  (${value.length})'
                      : value,
                  key: const ValueKey('share-code'),
                  style: const TextStyle(fontSize: 12, color: Tone.paper),
                  maxLines: 6,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(c.tr('close')),
        ),
        FilledButton.icon(
          key: const ValueKey('share-copy'),
          icon: const Icon(Icons.copy_all_outlined, size: 18),
          onPressed: () async {
            await copyText(context, value);
            if (c.mounted) Navigator.pop(c);
          },
          label: Text(c.tr('copyShare')),
        ),
      ],
    ),
  );
}

Future<String?> receiveText(BuildContext context, String title, String hint) =>
    showDialog<String>(
      context: context,
      builder: (c) => _ReceiveBox(title: title, hint: hint),
    );

class _ReceiveBox extends StatefulWidget {
  const _ReceiveBox({required this.title, required this.hint});
  final String title, hint;

  @override
  State<_ReceiveBox> createState() => _ReceiveBoxState();
}

class _ReceiveBoxState extends State<_ReceiveBox> {
  final _field = TextEditingController();
  bool _error = false;
  Future<void> _paste() async {
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clipboard?.text?.trim();
      if (!mounted) return;
      if (text != null && text.isNotEmpty) {
        // Avoid laying out several megabytes of Base64 in the input field.
        if (text.length > 65536) {
          Navigator.pop(context, text);
        } else {
          _field.text = text;
        }
        return;
      }
    } catch (_) {
      // The user may still paste via the platform's text editing menu.
    }
    if (mounted) setState(() => _error = true);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: TextField(
          key: const ValueKey('import-text'),
          controller: _field,
          minLines: 3,
          maxLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: widget.hint,
            errorText: _error ? context.tr('paste.failed') : null,
            errorMaxLines: 2,
            suffixIcon: IconButton(
              tooltip: context.tr('paste'),
              onPressed: _paste,
              icon: const Icon(Icons.content_paste_outlined, size: 20),
            ),
          ),
          onChanged: (_) {
            if (_error) setState(() => _error = false);
          },
          style: const TextStyle(fontSize: 13),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        key: const ValueKey('import-ok'),
        onPressed: () => Navigator.pop(context, _field.text.trim()),
        child: Text(context.tr('ok')),
      ),
    ],
  );
}
