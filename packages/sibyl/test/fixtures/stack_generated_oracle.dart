// Meta-test fixture: the stack law with no examples, only a generated
// campaign. Run by hegel_engine_test.dart.
import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/hegel.dart';
import 'package:sibyl/sibyl.dart';

import 'stack_oracle.dart' show Ops, check, driver, model;

/// Up to 10 operations: a push of 0–9 or a pop.
final Generator<Ops> stackOps = lists(
  oneOf([
    integers(min: 0, max: 9).map((n) => 'push $n'),
    sampled(['pop']),
  ]),
  maxSize: 10,
);

void main() {
  oracleProperty<Ops, List<Observation>>(
    id: 'stack.capacity',
    law: const Law(
      statement:
          'A push at capacity throws StateError and leaves the stack '
          'unchanged; pop returns the most recent element.',
      authority: 'BoundedStack dartdoc',
      limits: 'Values are small ints; capacity is fixed at 3.',
    ),
    owns: const ['test/fixtures/bounded_stack.dart#BoundedStack'],
    generated: hegelHistories(stackOps),
    model: model,
    driver: driver,
    check: check,
  );
}
