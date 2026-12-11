// Meta-test fixture: a driver that observes a counter, so it is not
// deterministic. Run by oracle_property_test.dart.
import 'package:sibyl/sibyl.dart';

var _calls = 0;

void main() {
  oracleProperty<int, void>(
    id: 'counter.stable',
    law: const Law(
      statement: 'Observations depend only on the history.',
      authority: 'sibyl determinism rule',
      limits: 'none',
    ),
    owns: const [],
    examples: const [1],
    model: (_) {},
    driver: (history, observe) => observe('calls', _calls++),
    check: (_, _, _) => pass,
  );
}
