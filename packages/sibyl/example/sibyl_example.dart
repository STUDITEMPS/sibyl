// An oracle for a bounded stack. Run it with:
//
//   dart test example/sibyl_example.dart
import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/hegel.dart';
import 'package:sibyl/sibyl.dart';

/// Thrown by [BoundedStack] when it refuses an operation.
final class StackException(final String message) implements Exception;

/// A stack holding at most [capacity] elements; a push at capacity throws.
class BoundedStack(final int capacity) {
  final List<int> _items = [];

  int get length => _items.length;

  void push(int value) {
    if (_items.length == capacity) throw StackException('full');
    _items.add(value);
  }

  int pop() {
    if (_items.isEmpty) throw StackException('empty');
    return _items.removeLast();
  }
}

/// A history: `null` pops, a number pushes it.
typedef Ops = List<int?>;

const capacity = 3;

/// The model, from a plain list: a push gives the new length, a pop the
/// value, and a refused operation the error message.
List<Object> model(Ops ops) {
  final items = <int>[];
  final expected = <Object>[];
  for (final op in ops) {
    if (op == null) {
      expected.add(items.isEmpty ? 'empty' : items.removeLast());
    } else if (items.length == capacity) {
      expected.add('full');
    } else {
      items.add(op);
      expected.add(items.length);
    }
  }
  return expected;
}

/// The driver: runs the history against the real stack.
void driver(Ops ops, Observe observe) {
  final stack = BoundedStack(capacity);
  for (final op in ops) {
    try {
      if (op == null) {
        observe('op', stack.pop());
      } else {
        stack.push(op);
        observe('op', stack.length);
      }
    } on StackException catch (e) {
      observe('op', e.message);
    }
  }
}

Verdict check(Ops ops, List<Observation> observations, List<Object> expected) =>
    differs(
      'op',
      actual: [for (final o in observations) o.value],
      expected: expected,
    ) ??
    pass;

void main() {
  oracleProperty<Ops, List<Object>>(
    id: 'stack.capacity',
    law: const Law(
      statement:
          'A push at capacity throws and leaves the stack unchanged; '
          'pop returns the most recent element.',
      authority: 'BoundedStack dartdoc',
      limits: 'Values are small ints; capacity is fixed at 3.',
    ),
    owns: const ['example/sibyl_example.dart#BoundedStack'],
    examples: const [
      [1, 2, null],
      [1, 2, 3, 4, null],
    ],
    generated: hegelHistories(
      lists(integers(min: 0, max: 9).map<int?>((n) => n == 0 ? null : n)),
    ),
    model: model,
    driver: driver,
    check: check,
  );
}
