# sibyl_flutter

[![pub package](https://img.shields.io/pub/v/sibyl_flutter.svg)](https://pub.dev/packages/sibyl_flutter)
[![CI](https://github.com/STUDITEMPS/sibyl/actions/workflows/sibyl_flutter.yaml/badge.svg)](https://github.com/STUDITEMPS/sibyl/actions/workflows/sibyl_flutter.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](https://github.com/STUDITEMPS/sibyl/blob/main/LICENSE)

Widget oracles for Flutter, built on [`sibyl`](https://pub.dev/packages/sibyl). `oracleWidgetProperty` takes
the same options as `oracleProperty`, with two differences: the driver gets
the test's `WidgetTester`, and `generated` is a hegel `Generator`, run in
`hegelFlutterWidgetTest`.

## Install

```bash
flutter pub add dev:sibyl dev:sibyl_flutter
```

## Usage

```dart
// test/oracle/count_stepper_oracle_test.dart
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/count_stepper.dart';

void main() {
  oracleWidgetProperty<List<String>, List<int>>(
    id: 'stepper.clamp',
    law: const Law(
      statement: 'After every tap the stepper shows its count clamped to 0–9.',
      authority: 'CountStepper dartdoc',
      limits: 'Taps only; no keyboard or semantics actions.',
    ),
    owns: const ['lib/count_stepper.dart#CountStepper'],
    examples: const [
      ['+', '+', '-'],
    ],
    generated: lists(sampled(['+', '-']), maxSize: 30),
    model: (taps) {
      var count = 0;
      return [
        for (final tap in taps)
          count = (tap == '+' ? count + 1 : count - 1).clamp(0, 9),
      ];
    },
    driver: (tester, taps, observe) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: CountStepper(),
        ),
      );
      for (final tap in taps) {
        await tester.tap(find.byKey(Key(tap == '+' ? 'plus' : 'minus')));
        await tester.pump();
        final text = tester.widget<Text>(find.byKey(const Key('count')));
        observe('count', int.parse(text.data!));
      }
    },
    check: (taps, observations, expected) =>
        differs(
          'count',
          actual: [for (final o in observations) o.value],
          expected: expected,
        ) ??
        pass,
  );
}
```

Examples, `determinism` and calibrations run in `testWidgets`; each driver
run starts from an empty widget tree, and a framework exception the tester
catches becomes a `throws` observation. A failure's replay line uses
`flutter test`:

```bash
HEGEL_DATABASE=0 SIBYL_SEED=<n> flutter test test/oracle/count_stepper_oracle_test.dart --plain-name 'stepper.clamp generated'
```

A calibration's `driver:` gets no `WidgetTester`; use `corrupt:` to derive
wrong observations from a real widget run. See the
[repository README](https://github.com/STUDITEMPS/sibyl#readme) for more.
