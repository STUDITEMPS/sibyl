# sibyl

Oracle-based property testing for Dart, after
[TanStack Oracles](https://tanstack.com/blog/introducing-tanstack-oracles).
One `oracleProperty` call holds one **law**: an independent **model**
predicts the outcome of a **history**, a **driver** runs production and
records observations, and a **check** returns a verdict.

## Install

Add it with hegel pinned to exactly `0.12.0`; hegel's failure replay is bound
to the version:

```bash
dart pub add dev:sibyl dev:hegeltest:0.12.0
```

## Usage

```dart
// test/oracle/cart_total_oracle_test.dart
import 'package:sibyl/sibyl.dart';
import 'package:sibyl/hegel.dart';
import 'package:hegeltest/hegeltest.dart';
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

`dart test` runs a group `cart.total` with one test per example,
`determinism`, any `calibration: <name>` tests, and a `generated` campaign
whose seed and replay line are printed:

```bash
HEGEL_DATABASE=0 SIBYL_SEED=<n> dart test test/oracle/cart_total_oracle_test.dart --plain-name 'cart.total generated'
```

## Libraries

- `package:sibyl/sibyl.dart`: `oracleProperty`, `Law`, `Observation`,
  `Verdict`, `pass`, `Violation`, `differs`, `Calibration`, `HistorySource`,
  `OracleViolation`, `OracleError`.
- `package:sibyl/hegel.dart`: `hegelHistories`, the hegel engine.
- `package:sibyl/runner.dart`: the seam that engines and
  `sibyl_flutter` build on.

See the [root README](../../README.md) for the full quickstart, replay and
gap finding.
