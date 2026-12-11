// Meta-test fixture: a passing generated campaign that prints every history
// it draws. Run by hegel_engine_test.dart to show SIBYL_SEED reaches hegel.
import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/hegel.dart';
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<List<int>, List<int>>(
    id: 'seeded',
    law: const Law(
      statement: 'The echo equals the input.',
      authority: 'test',
      limits: 'none',
    ),
    owns: const [],
    generated: hegelHistories(lists(integers(min: 0, max: 999), maxSize: 5)),
    runs: 10,
    model: (history) => history,
    driver: (history, observe) {
      // The test reads this line back.
      // ignore: avoid_print
      print('history: $history');
      observe('echo', history);
    },
    check: (history, observations, expected) =>
        differs(
          'echo',
          actual: observations.single.value,
          expected: expected,
        ) ??
        pass,
  );
}
