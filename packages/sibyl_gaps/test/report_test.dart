import 'dart:convert';
import 'dart:io';

import 'package:sibyl_gaps/sibyl_gaps.dart';
import 'package:test/test.dart';

const _owned = [
  OwnedRange(
    id: 'push',
    testFile: 'test/stack_test.dart',
    file: 'lib/stack.dart',
    lines: LineRange(9, 14),
  ),
  OwnedRange(
    id: 'pop',
    testFile: 'test/stack_test.dart',
    file: 'lib/stack.dart',
    lines: LineRange(16, 18),
  ),
  OwnedRange(
    id: 'fifo-order',
    testFile: 'test/fifo_test.dart',
    file: 'lib/fifo.dart',
  ),
  OwnedRange(
    id: 'fifo-length',
    testFile: 'test/fifo_test.dart',
    file: 'lib/fifo.dart',
  ),
];

const _libFiles = ['lib/fifo.dart', 'lib/stack.dart', 'lib/util.dart'];

void main() {
  final mutants = parseReport(
    File('test/fixtures/mutation_report.json').readAsStringSync(),
  );
  final report = classify(mutants, _owned, libFiles: _libFiles);

  List<String> places(List<Mutant> mutants) => [
    for (final m in mutants) m.place,
  ];

  test('parseReport reads every mutant of the Stryker report', () {
    expect(
      [for (final m in mutants) (m.place, m.column, m.mutatorName, m.status)],
      [
        ('lib/stack.dart:L10:C23', 23, 'EqualityOperator', 'Survived'),
        ('lib/stack.dart:L11:C7', 7, 'RemoveCall', 'Killed'),
        ('lib/stack.dart:L13:C5', 5, 'RemoveCall', 'Timeout'),
        ('lib/stack.dart:L16:C13', 13, 'BlockStatement', 'CompileError'),
        ('lib/stack.dart:L20:C36', 36, 'EqualityOperator', 'Survived'),
        ('lib/fifo.dart:L4:C26', 26, 'RemoveCall', 'Killed'),
        ('lib/fifo.dart:L6:C33', 33, 'NumberLiteral', 'Survived'),
      ],
    );
  });

  group('classify', () {
    test('a survivor inside an owned range is a gap of every owner', () {
      expect(report.gaps.map((g) => (g.mutant.place, g.owners.join(','))), [
        ('lib/stack.dart:L10:C23', 'push'),
        ('lib/fifo.dart:L6:C33', 'fifo-length,fifo-order'),
      ]);
    });

    test('a survivor outside every owned range is outside-owned', () {
      expect(places(report.outsideOwned), ['lib/stack.dart:L20:C36']);
    });

    test('an external Timeout has no known budget', () {
      expect(places(report.indeterminate), ['lib/stack.dart:L13:C5']);
    });

    test('running out of copy time leaves a gap for a keyed rerun', () {
      const mutant = Mutant(
        file: 'lib/stack.dart',
        line: 13,
        column: 5,
        mutatorName: 'RemoveCall',
        replacement: ';',
        status: 'Timeout',
        testsStarted: 2,
        key: 'remove-add',
        replay: "dart run sibyl:replay dart test/stack_test.dart 'push generated' 20261210",
      );
      final timed = classify([mutant], _owned);
      expect(timed.exitCode, 1);
      expect(timed.gaps.single.line, contains('gap timeout'));
      expect(timed.gaps.single.directive, contains('2 tests started'));
      expect(renderSummary(timed), contains(mutant.replay));
      final json = jsonDecode(renderGapsJson(timed)) as Map<String, Object?>;
      final gap = (json['gaps']! as List<Object?>).single;
      expect(gap, containsPair('key', 'remove-add'));
      expect(gap, containsPair('cause', 'out of time'));
    });

    test('a CompileError is counted only; Killed is counted', () {
      expect(report.compileErrors, 1);
      expect(report.killed, 2);
    });

    test('a lib/ file that no oracle owns is unowned', () {
      expect(report.unowned, ['lib/util.dart']);
    });

    test('a report file that no oracle owns is unowned, not classified', () {
      final partial = classify(mutants, _owned.take(2).toList());
      expect(partial.unowned, ['lib/fifo.dart']);
      expect(partial.gaps.map((g) => g.mutant.place), [
        'lib/stack.dart:L10:C23',
      ]);
      expect(partial.killed, 1);
    });
  });

  group('exit code', () {
    test('is 1 when owned survivors remain', () {
      expect(report.exitCode, 1);
    });

    test('is 0 when survivors are only outside-owned, Timeout or unowned', () {
      final pop = classify(mutants, [_owned[1]], libFiles: _libFiles);
      expect(pop.gaps, isEmpty);
      expect(places(pop.outsideOwned), [
        'lib/stack.dart:L10:C23',
        'lib/stack.dart:L20:C36',
      ]);
      expect(pop.unowned, ['lib/fifo.dart', 'lib/util.dart']);
      expect(pop.exitCode, 0);
    });

    test('is 0 for a report without survivors', () {
      expect(classify(const [], _owned).exitCode, 0);
    });
  });

  group('output', () {
    test('one greppable line and one directive per gap', () {
      final gap = report.gaps.last;
      expect(
        gap.line,
        "sibyl_gaps: gap survived lib/fifo.dart:L6:C33 NumberLiteral '0' -> '1' "
        'owners=fifo-length,fifo-order',
      );
      expect(
        gap.directive,
        'Add a history that reaches line 6 and an observation the change '
        'alters, then make law `fifo-length` or `fifo-order` reject it — or '
        'delete the code if it is dead.',
      );
      expect(
        report.gaps.first.directive,
        contains(
          'reaches line 10 and an observation the change alters, then '
          'make law `push` reject it — or delete the code if it is dead.',
        ),
      );
    });

    test('a replacement with a line break stays on one line', () {
      const gap = Gap(
        Mutant(
          file: 'lib/a.dart',
          line: 3,
          column: 1,
          mutatorName: 'BlockStatement',
          replacement: '{\n}',
          status: 'Survived',
        ),
        ['a'],
      );
      expect(
        gap.line,
        r"sibyl_gaps: gap survived lib/a.dart:L3:C1 BlockStatement '{\n}' "
        'owners=a',
      );
    });

    test('renderLines lists gaps, other classes, warnings and counts', () {
      expect(renderLines(report), [
        "sibyl_gaps: gap survived lib/stack.dart:L10:C23 EqualityOperator '>=' -> '>' owners=push",
        '  ${report.gaps.first.directive}',
        "sibyl_gaps: gap survived lib/fifo.dart:L6:C33 NumberLiteral '0' -> '1' owners=fifo-length,fifo-order",
        '  ${report.gaps.last.directive}',
        "sibyl_gaps: outside-owned lib/stack.dart:L20:C36 EqualityOperator '==' -> '!='",
        "sibyl_gaps: indeterminate lib/stack.dart:L13:C5 RemoveCall '_items.add(value);' -> ';' (Timeout)",
        'sibyl_gaps: warning: unowned lib/util.dart: no oracle owns it',
        'sibyl_gaps: 2 gap(s), 1 outside-owned, 1 indeterminate, 1 compile-error, 2 killed, 1 unowned file(s)',
      ]);
    });

    test('renderLines names ten unowned files, summary.md all', () {
      final many = classify(
        const [],
        const [],
        libFiles: [for (var i = 0; i < 12; i++) 'lib/f$i.dart'],
      );
      final lines = renderLines(many);
      expect(
        lines.where((l) => l.contains(': no oracle owns it')),
        hasLength(10),
      );
      expect(
        lines,
        contains(
          'sibyl_gaps: warning: 2 more unowned file(s), listed in summary.md',
        ),
      );
      expect(renderSummary(many), contains('`lib/f11.dart`'));
    });

    test('summary.md has the counts and every class', () {
      final summary = renderSummary(report);
      expect(summary, startsWith('# sibyl_gaps summary\n'));
      for (final row in [
        '| gap survived | 2 |',
        '| outside-owned | 1 |',
        '| indeterminate | 1 |',
        '| compile-error | 1 |',
        '| killed | 2 |',
        '| unowned files | 1 |',
        '- `${report.gaps.first.line}`',
        '  ${report.gaps.first.directive}',
        "## Outside owned ranges\n\n- `lib/stack.dart:L20:C36 EqualityOperator '==' -> '!='`",
        "## Indeterminate (Timeout)\n\n- `lib/stack.dart:L13:C5 RemoveCall '_items.add(value);' -> ';'`",
        '## Unowned files\n\n- `lib/util.dart`',
      ]) {
        expect(summary, contains(row));
      }
    });

    test('gaps.json has every class, with owners and directives', () {
      final json = jsonDecode(renderGapsJson(report)) as Map<String, Object?>;
      expect(json['version'], 1);
      expect(json['counts'], {
        'gaps': 2,
        'outsideOwned': 1,
        'indeterminate': 1,
        'compileErrors': 1,
        'killed': 2,
        'unowned': 1,
      });
      expect((json['gaps']! as List<Object?>).first, {
        'file': 'lib/stack.dart',
        'line': 10,
        'column': 23,
        'mutatorName': 'EqualityOperator',
        'replacement': '>',
        'original': '>=',
        'owners': ['push'],
        'directive': report.gaps.first.directive,
      });
      expect(json['outsideOwned'], [
        {
          'file': 'lib/stack.dart',
          'line': 20,
          'column': 36,
          'mutatorName': 'EqualityOperator',
          'replacement': '!=',
          'original': '==',
        },
      ]);
      expect((json['indeterminate']! as List<Object?>).single, {
        'file': 'lib/stack.dart',
        'line': 13,
        'column': 5,
        'mutatorName': 'RemoveCall',
        'replacement': ';',
        'original': '_items.add(value);',
      });
      expect(json['unowned'], ['lib/util.dart']);
    });
  });

  group('parseReport refuses what is not a finished report', () {
    Matcher internalError(String message) => throwsA(
      isA<InternalError>()
          .having((e) => e.exitCode, 'exitCode', 3)
          .having((e) => e.message, 'message', contains(message)),
    );

    test('text that is not JSON', () {
      expect(() => parseReport('{'), internalError('is not JSON'));
    });

    test('JSON without files', () {
      expect(() => parseReport('{}'), internalError('no "files" object'));
    });

    test('a file without mutants', () {
      expect(
        () => parseReport('{"files": {"lib/a.dart": {}}}'),
        internalError('no mutants list for lib/a.dart'),
      );
    });

    test('a mutant without a location', () {
      expect(
        () => parseReport(
          '{"files": {"lib/a.dart": {"mutants": [{"mutatorName": "X", '
          '"replacement": "y", "status": "Killed"}]}}}',
        ),
        internalError('mutant 0 of lib/a.dart is not a report mutant'),
      );
    });

    test('a Pending mutant of a --shard part', () {
      expect(
        () => parseReport(
          jsonEncode({
            'files': {
              'lib/a.dart': {
                'mutants': [
                  {
                    'mutatorName': 'X',
                    'replacement': 'y',
                    'status': 'Pending',
                    'location': {
                      'start': {'line': 1, 'column': 1},
                    },
                  },
                ],
              },
            },
          }),
        ),
        internalError('mutant 0 of lib/a.dart has status Pending'),
      );
    });
  });
}
