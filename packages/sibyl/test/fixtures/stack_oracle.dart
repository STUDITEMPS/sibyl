// Meta-test fixture: run by oracle_property_test.dart and calibration_test.dart
// through `dart test <this file> --reporter json`.
import 'package:sibyl/sibyl.dart';

import 'bounded_stack.dart';

typedef Ops = List<String>;

const capacity = 3;

/// The model: a plain list with the documented capacity rule.
List<Observation> model(Ops ops) {
  final items = <int>[];
  final expected = <Observation>[];
  for (final op in ops) {
    if (op == 'pop') {
      if (items.isEmpty) {
        return [...expected, const Observation('throws', _empty)];
      }
      expected.add(Observation('pop', items.removeLast()));
    } else {
      if (items.length == capacity) {
        return [...expected, const Observation('throws', _full)];
      }
      items.add(int.parse(op.substring('push '.length)));
      expected.add(Observation('push', List.of(items)));
    }
  }
  return expected;
}

const _full = 'StateError: Bad state: full';
const _empty = 'StateError: Bad state: empty';

void driver(Ops ops, Observe observe) {
  final stack = BoundedStack(capacity);
  for (final op in ops) {
    if (op == 'pop') {
      observe('pop', stack.pop());
    } else {
      stack.push(int.parse(op.substring('push '.length)));
      observe('push', stack.items);
    }
  }
}

Verdict check(Ops ops, List<Observation> actual, List<Observation> expected) {
  for (var i = 0; i < expected.length; i++) {
    final e = expected[i];
    if (i >= actual.length) {
      return Violation(e.checkpoint, 'missing observation ${i + 1}');
    }
    final a = actual[i];
    final violation = differs(
      e.checkpoint,
      actual: (a.checkpoint, a.value),
      expected: (e.checkpoint, e.value),
    );
    if (violation != null) return violation;
  }
  if (actual.length > expected.length) {
    return Violation('end', 'unexpected ${actual[expected.length]}');
  }
  return pass;
}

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
    examples: const [
      ['push 1', 'push 2', 'pop'],
      ['push 1', 'push 2', 'push 3', 'push 4'],
    ],
    label: (ops) => ops.join(', '),
    model: model,
    driver: driver,
    check: check,
    calibrations: [
      Calibration(
        name: 'clean failed',
        history: const ['push 1', 'push 2', 'push 3', 'push 4'],
        corrupt: (observations) => observations,
        difference: 'anything',
      ),
      Calibration(
        name: 'check passed',
        history: const ['push 1', 'pop'],
        corrupt: (observations) => observations,
        difference: 'anything',
      ),
      Calibration(
        name: 'wrong reason',
        history: const ['push 1', 'pop'],
        corrupt: (observations) => [
          observations.first,
          const Observation('pop', 9),
        ],
        checkpoint: 'push',
        difference: 'expected 1, actual 9',
      ),
      Calibration(
        name: 'right law',
        history: const ['push 1', 'pop'],
        driver: _popsTwo,
        checkpoint: 'pop',
        difference: RegExp(r'expected 1, actual 2$'),
      ),
      Calibration(
        name: 'wrong difference',
        history: const ['push 1', 'pop'],
        driver: _popsTwo,
        checkpoint: 'pop',
        difference: 'expected 1, actual 7',
      ),
      Calibration(
        name: 'any checkpoint',
        history: const ['push 1', 'pop'],
        driver: _popsTwo,
        difference: RegExp(r'expected 1, actual 2$'),
      ),
      Calibration(
        name: 'any checkpoint, wrong difference',
        history: const ['push 1', 'pop'],
        driver: _popsTwo,
        difference: 'expected 1, actual 7',
      ),
    ],
  );
}

/// A broken driver: the pop returns 2 where the model expects 1.
void _popsTwo(Ops ops, Observe observe) {
  observe('push', [1]);
  observe('pop', 2);
}
