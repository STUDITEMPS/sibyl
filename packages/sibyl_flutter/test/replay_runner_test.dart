import 'package:flutter_test/flutter_test.dart';
import 'package:sibyl/runner.dart';
import 'package:sibyl/sibyl.dart';

void main() {
  test('an oracleProperty run by flutter test replays with flutter', () {
    final oracle = Oracle<int, int>(
      id: 'echo',
      law: const Law(statement: 'echo', authority: 'test', limits: 'none'),
      model: (n) => n,
      driver: (n, observe) => observe('n', n),
      check: (n, observations, expected) => pass,
      suitePath: 'test/echo_test.dart',
    );
    expect(
      replayLine(oracle, seed: 7),
      allOf(
        startsWith('dart run sibyl:replay flutter test/echo_test.dart '),
        endsWith("' 7"),
      ),
    );
  });
}
