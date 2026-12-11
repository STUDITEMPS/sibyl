# sibyl_gaps example

Take a package with an oracle that owns `lib/cart.dart`:

```dart
oracleProperty<Cart, Money>(
  id: 'cart.total',
  owns: const ['lib/cart.dart#Cart.total'],
  // law, examples, generated, model, driver, check ...
);
```

Run the gap finder against it:

```bash
dart run sibyl_gaps --package . --only lib/cart.dart --out /tmp/gaps
```

Each mutant the `cart.total` law does not catch is printed as a gap, with a
directive for the history that would catch it:

```text
sibyl_gaps: gap survived lib/cart.dart:L12 EqualityOperator '>=' -> '>' owners=cart.total
  Add a history that reaches line 12 and an observation the change alters, ...
```

The exit code is 0 when every owned mutant is caught and 1 when gaps remain,
so the run can gate CI. `/tmp/gaps` then holds `plan.json`, `mutation.json`,
`summary.md` and `gaps.json`.
