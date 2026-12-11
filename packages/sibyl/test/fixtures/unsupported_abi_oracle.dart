// Meta-test fixture: a generated campaign on an ABI hegel has no library for.
// Run by hegel_engine_test.dart.
import 'dart:ffi' show Abi;

import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/hegel.dart';
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<int, int>(
    id: 'echo',
    law: const Law(
      statement: 'The echo equals the input.',
      authority: 'test',
      limits: 'none',
    ),
    owns: const [],
    examples: const [1],
    generated: hegelHistories(integers(), abi: Abi.macosX64),
    model: (history) => history,
    driver: (history, observe) => observe('echo', history),
    check: (history, observations, expected) =>
        differs(
          'echo',
          actual: observations.single.value,
          expected: expected,
        ) ??
        pass,
  );
}
