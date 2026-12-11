// Meta-test fixture: a passing generated widget campaign that prints every
// history it draws. Run by widget_property_test.dart to show SIBYL_SEED
// reaches hegel.
import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';

void main() {
  oracleWidgetProperty<List<int>, List<int>>(
    id: 'seeded',
    law: const Law(
      statement: 'The echo equals the input.',
      authority: 'test',
      limits: 'none',
    ),
    owns: const [],
    generated: lists(integers(min: 0, max: 999), maxSize: 5),
    runs: 10,
    model: (history) => history,
    driver: (tester, history, observe) async {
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
