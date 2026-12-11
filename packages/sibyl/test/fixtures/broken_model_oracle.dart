// Meta-test fixture: an oracle whose model throws. Run by
// oracle_property_test.dart.
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<int, int>(
    id: 'broken.model',
    law: const Law(
      statement: 'The echo equals the input.',
      authority: 'test',
      limits: 'none',
    ),
    owns: const [],
    examples: const [1],
    model: (history) => throw StateError('model bug'),
    driver: (history, observe) => observe('echo', history),
    check: (history, observations, expected) => pass,
    calibrations: [
      Calibration(
        name: 'over the broken model',
        history: 1,
        corrupt: (observations) => const [Observation('echo', 2)],
        difference: 'anything',
      ),
    ],
  );
}
