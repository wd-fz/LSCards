import 'package:material_ui/material_ui.dart';

/// A complete replacement for the board, not a translucent layer. No offstage
/// hand, semantics or pointer targets survive the change of seat.
final class Handoff extends StatelessWidget {
  const Handoff({
    super.key,
    required this.seat,
    required this.title,
    required this.explanation,
    required this.confirm,
    required this.onReady,
  });
  final String seat, title, explanation, confirm;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff0d2225),
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.visibility_off_outlined,
                size: 36,
                color: Color(0xffb9c9be),
              ),
              const SizedBox(height: 18),
              Text(
                seat,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xffe7b571),
                  letterSpacing: 3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Color(0xfff1ead9),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                explanation,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xffb9c9be)),
              ),
              const SizedBox(height: 26),
              FilledButton.icon(
                key: const ValueKey('accept-seat'),
                onPressed: onReady,
                icon: const Icon(Icons.lock_open_outlined),
                label: Text(confirm),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
