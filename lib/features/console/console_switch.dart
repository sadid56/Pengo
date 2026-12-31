import 'package:material_ui/material_ui.dart';

class ConsoleSwitch extends StatelessWidget {
  const ConsoleSwitch(
      {super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: SizedBox(
            width: 84,
            child: FilledButton.tonal(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: const StadiumBorder(),
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            )),
      );
}
