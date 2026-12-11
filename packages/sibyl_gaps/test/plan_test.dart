import 'dart:convert';

import 'package:sibyl_gaps/sibyl_gaps.dart';
import 'package:test/test.dart';

void main() {
  test('one target per owned file, with the test files of all its owners', () {
    final plan = buildPlan(const [
      OwnedRange(
        id: 'b',
        testFile: 'test/z_test.dart',
        file: 'lib/stack.dart',
        lines: LineRange(3, 9),
      ),
      OwnedRange(id: 'a', testFile: 'test/a_test.dart', file: 'lib/stack.dart'),
      OwnedRange(
        id: 'a2',
        testFile: 'test/a_test.dart',
        file: 'lib/stack.dart',
        lines: LineRange(12, 14),
      ),
      OwnedRange(id: 'c', testFile: 'test/a_test.dart', file: 'lib/fifo.dart'),
    ]);
    expect(plan.toJson(), {
      'version': 1,
      'targets': [
        {
          'file': 'lib/fifo.dart',
          'tests': ['test/a_test.dart'],
        },
        {
          'file': 'lib/stack.dart',
          'tests': ['test/a_test.dart', 'test/z_test.dart'],
        },
      ],
    });
  });

  test('the encoded plan has only its version and targets', () {
    final encoded = buildPlan(const [
      OwnedRange(id: 'a', testFile: 'test/a_test.dart', file: 'lib/a.dart'),
    ]).encode();
    expect(jsonDecode(encoded), {
      'version': 1,
      'targets': [
        {
          'file': 'lib/a.dart',
          'tests': ['test/a_test.dart'],
        },
      ],
    });
    expect(
      encoded,
      '{\n'
      '  "version": 1,\n'
      '  "targets": [\n'
      '    {\n'
      '      "file": "lib/a.dart",\n'
      '      "tests": [\n'
      '        "test/a_test.dart"\n'
      '      ]\n'
      '    }\n'
      '  ]\n'
      '}\n',
    );
  });

  test('files and tests come from the targets, tests each once', () {
    final plan = buildPlan(const [
      OwnedRange(id: 'a', testFile: 'test/z_test.dart', file: 'lib/b.dart'),
      OwnedRange(id: 'b', testFile: 'test/a_test.dart', file: 'lib/b.dart'),
      OwnedRange(id: 'c', testFile: 'test/z_test.dart', file: 'lib/a.dart'),
    ]);
    expect(plan.files, ['lib/a.dart', 'lib/b.dart']);
    expect(plan.tests, ['test/a_test.dart', 'test/z_test.dart']);
  });

  test('refuses a plan without targets', () {
    expect(
      () => buildPlan(const []),
      throwsA(
        isA<Refusal>()
            .having((r) => r.exitCode, 'exitCode', 2)
            .having((r) => r.message, 'message', 'no oracle owns any code')
            .having((r) => r.fix, 'fix', contains('owns:')),
      ),
    );
  });
}
