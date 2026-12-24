# sibyl

[![pub package](https://img.shields.io/pub/v/sibyl.svg)](https://pub.dev/packages/sibyl)
[![CI](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml/badge.svg)](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](https://github.com/STUDITEMPS/sibyl/blob/main/LICENSE)

Oracle-based property testing for Dart, after
[TanStack Oracles](https://tanstack.com/blog/introducing-tanstack-oracles).
You state a behaviour rule once, and sibyl tests it against histories you
did not think of.

- **Laws, not examples.** One `oracleProperty` holds one rule. hegel
  generates histories for it and shrinks every failure to the smallest one.
- **An independent model.** A plain model predicts the outcome; a driver runs
  your production code; a check compares the two and says where they differ.
- **Failures you can rerun.** Every campaign prints its seed and a one-line
  replay command.
- **Checks that are checked.** Calibrations prove the check rejects a wrong
  answer for the right reason.
- **Gaps made visible.** [`sibyl_gaps`](https://pub.dev/packages/sibyl_gaps)
  mutates the code an oracle owns and lists every change no law catches.

## Install

```bash
dart pub add dev:sibyl
```

sibyl brings hegel, pinned exactly because hegel's failure replay is bound
to its version, and `package:sibyl/hegel.dart` re-exports hegel's generators.
You do not add `hegeltest` yourself.

## Quick start

```dart
// test/oracle/cart_total_oracle_test.dart
import 'package:sibyl/sibyl.dart';
import 'package:sibyl/hegel.dart';
import 'package:shop/cart.dart';

void main() {
  oracleProperty<List<int>, int>(
    id: 'cart.total',
    law: const Law(
      statement: 'cartTotal is the sum of the item prices, in cents.',
      authority: 'cartTotal dartdoc',
      limits: 'Prices are 0 to 10000 cents; no discounts.',
    ),
    owns: const ['lib/cart.dart#cartTotal'],
    examples: const [
      [],
      [250, 199],
    ],
    generated: hegelHistories(
      lists(integers(min: 0, max: 10000), maxSize: 20),
    ),
    model: (prices) => prices.fold(0, (sum, price) => sum + price),
    driver: (prices, observe) => observe('total', cartTotal(prices)),
    check: (prices, observations, expected) =>
        differs(
          'total',
          actual: [for (final o in observations) (o.checkpoint, o.value)],
          expected: [('total', expected)],
        ) ??
        pass,
  );
}
```

`dart test` runs a group `cart.total`: one test per example, `determinism`
(the driver observes the same history twice), one test per calibration, and
a `generated` campaign of up to 100 histories that hegel draws and shrinks.

## What a failure looks like

A bounded stack documents that a push at capacity throws `StateError`. This
one silently drops its oldest element instead. The campaign finds it and
shrinks the history to four pushes:

```text
OracleViolation: law 'stack.capacity' violated at checkpoint 'throws'
  law: A push at capacity throws StateError and leaves the stack unchanged; pop returns the most recent element.
  difference: at .$1: expected 'throws', actual 'push'
  actual: ('push', [0, 0, 0])
  expected: ('throws', 'StateError: Bad state: full')
  history: ['push 0', 'push 0', 'push 0', 'push 0']
  observations: [push: [0], push: [0, 0], push: [0, 0, 0], push: [0, 0, 0]]
  replay: dart run sibyl:replay dart test/oracle/stack_oracle_test.dart 'stack.capacity generated' 7
```

The replay command verifies that this exact campaign ran. It disables
hegel's failure database so the seed determines the histories.

## Why oracles?

| | Example tests | An oracle |
|---|---|---|
| Inputs | the cases you wrote | your examples, plus histories hegel generates |
| Expected values | written by hand, per case | computed by an independent model |
| A failure shows | the case that failed | the smallest failing history, the law, and a replay line |
| Trust in the check | assumed | calibrations prove it fails for the right reason |
| What it misses | unknown | listed by `sibyl_gaps`, mutant by mutant |

Keep your example tests; an oracle covers a rule, not a case.

## Find what your laws miss

```bash
dart pub add dev:sibyl_gaps
dart run sibyl_gaps --package . --only lib/cart.dart
```

```text
sibyl_gaps: gap survived lib/cart.dart:L12 EqualityOperator '>=' -> '>' owners=cart.total
  Add a history that reaches line 12 and an observation the change alters, ...
```

Each gap is a change to owned code that no law noticed: a history the
generator never produces, or an observation the check never compares.

## Packages

| Package | What it does |
|---|---|
| [`sibyl`](https://pub.dev/packages/sibyl) | Laws, verdicts, `oracleProperty`, calibration and the hegel engine |
| [`sibyl_flutter`](https://pub.dev/packages/sibyl_flutter) | `oracleWidgetProperty` for widget oracles |
| [`sibyl_gaps`](https://pub.dev/packages/sibyl_gaps) | The gap finder: mutants of owned code, judged in one test run |
| [`sibyl_lints`](https://pub.dev/packages/sibyl_lints) | An analyzer plugin whose `pure_model` rule keeps models and checks pure |

## Agent skills

The repository ships seven agent skills (explore, explain, visualize, design,
setup, review, evaluate-review) that teach a coding agent to find laws,
draw histories, write oracles and close gaps.

```bash
npx skills add STUDITEMPS/sibyl
```

## Libraries

- `package:sibyl/sibyl.dart`: `oracleProperty`, `Law`, `Observation`,
  `Verdict`, `pass`, `Violation`, `differs`, `Calibration`, `HistorySource`,
  `OracleViolation`, `OracleError`.
- `package:sibyl/hegel.dart`: `hegelHistories`, the hegel engine, and hegel's
  generators (`integers`, `lists`, `oneOf`, …).
- `package:sibyl/runner.dart`: the seam that engines and `sibyl_flutter`
  build on.

## Project state

0.1.0 is the first release: the API may still change before 1.0. sibyl runs
on the Dart VM (it uses `dart:io`), and hegel's native library covers macOS
arm64, Linux x64 and arm64, and Windows x64 and arm64; on other platforms
generated campaigns are skipped with a reason while examples and
calibrations still run. The
[repository README](https://github.com/STUDITEMPS/sibyl#readme) has the full
walkthrough, the replay and gap-finder details, and what is deferred.

## License

MIT, see [LICENSE](https://github.com/STUDITEMPS/sibyl/blob/main/LICENSE).
Ported from TanStack Oracles and, for the mutators, from dart_mutant, both
MIT; their notices are included.
