// Meta-test fixture: a widget oracle on an ABI without libhegel. Run by
// widget_property_test.dart.
import 'dart:ffi' show Abi;

import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';

void main() {
  oracleWidgetProperty<int, int>(
    id: 'echo',
    law: const Law(
      statement: 'The echo equals the input.',
      authority: 'test',
      limits: 'none',
    ),
    owns: const [],
    examples: const [1],
    generated: integers(min: 0, max: 9),
    abi: Abi.macosX64,
    model: (h) => h,
    driver: (tester, h, observe) async => observe('echo', h),
    check: (h, observations, expected) =>
        differs(
          'echo',
          actual: observations.single.value,
          expected: expected,
        ) ??
        pass,
  );
}
