// A widget oracle for a clamped counter. Run it with:
//
//   flutter test example/sibyl_flutter_example.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';

/// A counter with − and + buttons, clamped to 0–9.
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
          if (_count < 9) _count++;
        }),
        child: const Text('+'),
      ),
    ],
  );
}

/// Taps, in order: `'+'` or `'-'`.
typedef Taps = List<String>;

/// The model: the displayed count after each tap, clamped to 0–9.
List<int> model(Taps taps) {
  var count = 0;
  return [
    for (final tap in taps)
      count = (tap == '+' ? count + 1 : count - 1).clamp(0, 9),
  ];
}

/// The driver: taps the real widget and observes the shown count.
Future<void> driver(WidgetTester tester, Taps taps, Observe observe) async {
  await tester.pumpWidget(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: CountStepper()),
    ),
  );
  for (final tap in taps) {
    await tester.tap(find.byKey(Key(tap == '+' ? 'plus' : 'minus')));
    await tester.pump();
    final text = tester.widget<Text>(find.byKey(const Key('count')));
    observe('count', int.parse(text.data!));
  }
}

Verdict check(Taps taps, List<Observation> observations, List<int> expected) =>
    differs(
      'count',
      actual: [for (final o in observations) o.value],
      expected: expected,
    ) ??
    pass;

void main() {
  oracleWidgetProperty<Taps, List<int>>(
    id: 'stepper.clamp',
    law: const Law(
      statement: 'After every tap the stepper shows its count clamped to 0–9.',
      authority: 'CountStepper dartdoc',
      limits: 'Taps only; no keyboard or semantics actions.',
    ),
    owns: const ['example/sibyl_flutter_example.dart#CountStepper'],
    examples: const [
      ['+', '+', '-'],
      ['-', '+'],
    ],
    // Three taps in four on +, so runs climb past 9.
    generated: lists(
      integers(min: 0, max: 3).map((n) => n == 0 ? '-' : '+'),
      maxSize: 30,
    ),
    model: model,
    driver: driver,
    check: check,
  );
}
