import 'package:flutter/widgets.dart';

/// A counter with − and + buttons, documented as clamped to 0–9.
///
/// Planted bug: a tap on + at 9 shows 10.
class const CountStepper({super.key}) extends StatefulWidget {
  @override
  State<CountStepper> createState() => _CountStepperState();
}

class _CountStepperState() extends State<CountStepper> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      GestureDetector(
        key: const Key('minus'),
        onTap: () => setState(() {
          if (_count > 0) _count--;
        }),
        child: const Text('−'),
      ),
      Text('$_count', key: const Key('count')),
      GestureDetector(
        key: const Key('plus'),
        onTap: () => setState(() {
          if (_count <= 9) _count++; // Planted bug: should be `< 9`.
        }),
        child: const Text('+'),
      ),
    ],
  );
}
