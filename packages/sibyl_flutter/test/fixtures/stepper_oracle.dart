// Meta-test fixture: run by widget_property_test.dart through
// `flutter test <this file> --reporter json`.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';

import 'stepper_widget.dart';

/// Taps, in order: `'+'` or `'-'`.
typedef Taps = List<String>;

/// Up to 30 taps, three in four on +, so runs climb past 9.
final Generator<Taps> taps = lists(
  integers(min: 0, max: 3).map((n) => n == 0 ? '-' : '+'),
  maxSize: 30,
);

/// The model: the displayed count after each tap, clamped to 0–9.
List<int> model(Taps taps) {
  var count = 0;
  return [
    for (final tap in taps)
      count = (tap == '+' ? count + 1 : count - 1).clamp(0, 9),
  ];
}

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
      actual: [for (final o in observations) (o.checkpoint, o.value)],
      expected: [for (final count in expected) ('count', count)],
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
    owns: const ['test/fixtures/stepper_widget.dart#CountStepper'],
    examples: const [
      ['+', '+', '-'],
      ['-', '+'],
    ],
    label: (taps) => taps.join(),
    generated: taps,
    model: model,
    driver: driver,
    check: check,
    calibrations: [
      Calibration(
        name: 'an off-by-one count',
        history: const ['+'],
        checkpoint: 'count',
        difference: 'at [0].\$2: expected 1, actual 2',
        corrupt: (observations) => [
          for (final o in observations)
            Observation(o.checkpoint, (o.value! as int) + 1),
        ],
      ),
    ],
  );
}
