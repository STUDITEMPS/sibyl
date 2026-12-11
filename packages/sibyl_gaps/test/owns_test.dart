import 'dart:io';

import 'package:sibyl_gaps/sibyl_gaps.dart';
import 'package:test/test.dart';

const _testFile = 'test/stack_oracle_test.dart';

const _oracles = '''
import 'package:sibyl/sibyl.dart' as d;
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<List<int>, int>(
    id: 'stack-capacity',
    law: law,
    owns: const ['lib/stack.dart#BoundedStack.push', 'lib/fifo.dart'],
    model: model,
    driver: driver,
    check: check,
  );
  group('nested', () {
    d.oracleWidgetProperty(id: 'stepper', owns: ['lib/stepper.dart']);
  });
  oracleProperty(id: 'empty', owns: const []);
  notAnOracle(id: 'other', owns: const ['lib/nope.dart']);
}
''';

const _stack = '''
/// A stack that drops its oldest item when full.
class BoundedStack {
  BoundedStack(this.capacity);

  BoundedStack.unit() : capacity = 1;

  final int capacity;
  final _items = <int>[];

  void push(int value) {
    if (_items.length >= capacity) {
      _items.removeAt(0);
    }
    _items.add(value);
  }

  int get top => _items.last;
  set top(int value) => _items.last = value;
}

int twice(int x) => x * 2;

final limit = 3, other = 4;

enum Mode { fast, slow; bool get isFast => this == fast; }

mixin Loud { String shout(String s) => s.toUpperCase(); }

extension Halves on int { int get half => this ~/ 2; }

typedef Pair = (int, int);
''';

void main() {
  group('scanOwns', () {
    test('reads id: and owns: of every oracle call, prefixed or nested', () {
      final oracles = scanOwns(_testFile, _oracles);
      expect(
        [for (final o in oracles) (o.id, o.testFile, o.line, o.owns.join(' '))],
        [
          (
            'stack-capacity',
            _testFile,
            5,
            'lib/stack.dart#BoundedStack.push lib/fifo.dart',
          ),
          ('stepper', _testFile, 14, 'lib/stepper.dart'),
          ('empty', _testFile, 16, ''),
        ],
      );
    });

    test('warns about an id that two test files declare', () {
      const a = OracleOwns(
        id: 'x',
        testFile: 'test/a_test.dart',
        line: 1,
        owns: ['lib/x.dart'],
      );
      const b = OracleOwns(
        id: 'x',
        testFile: 'test/probe/a_copy_test.dart',
        line: 1,
        owns: ['lib/x.dart'],
      );
      expect(ownsWarnings([a, b, a]), [
        'warning: x is declared in test/a_test.dart and test/probe/a_copy_test.dart; each of them is an owner test',
      ]);
    });

    test('warns about an oracle that owns nothing', () {
      expect(ownsWarnings(scanOwns(_testFile, _oracles)), [
        'warning: empty owns nothing',
      ]);
    });

    test('refuses an owns: that is not a list literal', () {
      expectRefusal(
        () => scanOwns(_testFile, '''
void main() {
  final mine = ['lib/x.dart'];
  oracleProperty(id: 'a', owns: mine);
}
'''),
        message:
            "$_testFile:3: oracle 'a' has an owns: that is not a list "
            'of string literals',
        fix: 'write owns: as a list of string literals',
      );
    });

    test('refuses an owns: element that is not a string literal', () {
      for (final element in [r"'lib/$name.dart'", 'path', "...['x']"]) {
        expectRefusal(
          () => scanOwns(
            _testFile,
            "void main() { oracleProperty(id: 'a', owns: [$element]); }",
          ),
          message: "oracle 'a' has an owns: that is not a list",
          fix: 'write owns: as a list of string literals',
        );
      }
    });

    test('refuses a missing owns:', () {
      expectRefusal(
        () => scanOwns(_testFile, "void main() { oracleProperty(id: 'a'); }"),
        message: "oracle 'a' has an owns: that is not a list",
        fix: 'write owns:',
      );
    });

    test('refuses an id: that is not a string literal', () {
      expectRefusal(
        () => scanOwns(
          _testFile,
          'void main() { oracleProperty(id: name, owns: const []); }',
        ),
        message:
            '$_testFile:1: oracleProperty has an id: that is not a '
            'string literal',
        fix: 'write the id as a string literal',
      );
    });
  });

  group('scanOwns on the real oracle fixtures', () {
    // sibyl_gaps matches the oracle functions by name, without depending
    // on sibyl; these fixtures call the real signatures.
    (String, int, String) found(String path) {
      final oracle = scanOwns(path, File(path).readAsStringSync()).single;
      return (oracle.id, oracle.line, oracle.owns.single);
    }

    test('finds the oracleProperty of the sibyl stack fixture', () {
      expect(found('../sibyl/test/fixtures/stack_oracle.dart'), (
        'stack.capacity',
        68,
        'test/fixtures/bounded_stack.dart#BoundedStack',
      ));
    });

    test('finds the oracleWidgetProperty of the sibyl_flutter stepper '
        'fixture', () {
      expect(found('../sibyl_flutter/test/fixtures/stepper_oracle.dart'), (
        'stepper.clamp',
        52,
        'test/fixtures/stepper_widget.dart#CountStepper',
      ));
    });
  });

  group('ownedRanges', () {
    String? read(String path) => switch (path) {
      'lib/stack.dart' => _stack,
      'lib/fifo.dart' => 'class Fifo {}\n',
      _ => null,
    };

    List<(String, String, String, LineRange?)> rangesOf(List<String> owns) => [
      for (final range in ownedRanges([
        OracleOwns(id: 'law', testFile: _testFile, line: 7, owns: owns),
      ], read))
        (range.id, range.testFile, range.file, range.lines),
    ];

    LineRange? only(String entry) => rangesOf([entry]).single.$4;

    test('a file owns the whole file', () {
      expect(rangesOf(['lib/fifo.dart']), [
        ('law', _testFile, 'lib/fifo.dart', null),
      ]);
    });

    test('a path is normalized', () {
      expect(rangesOf(['lib/./fifo.dart']).single.$3, 'lib/fifo.dart');
    });

    test('#Name owns the lines of a top-level declaration', () {
      expect(only('lib/stack.dart#BoundedStack'), const LineRange(1, 19));
      expect(only('lib/stack.dart#twice'), const LineRange(21, 21));
      expect(only('lib/stack.dart#other'), const LineRange(23, 23));
      expect(only('lib/stack.dart#Mode'), const LineRange(25, 25));
      expect(only('lib/stack.dart#Loud'), const LineRange(27, 27));
      expect(only('lib/stack.dart#Halves'), const LineRange(29, 29));
      expect(only('lib/stack.dart#Pair'), const LineRange(31, 31));
    });

    test('#Class.member owns the lines of a member', () {
      expect(only('lib/stack.dart#BoundedStack.push'), const LineRange(10, 15));
      expect(
        only('lib/stack.dart#BoundedStack.capacity'),
        const LineRange(7, 7),
      );
      expect(only('lib/stack.dart#BoundedStack.unit'), const LineRange(5, 5));
      expect(only('lib/stack.dart#BoundedStack.new'), const LineRange(3, 3));
      expect(only('lib/stack.dart#Mode.isFast'), const LineRange(25, 25));
      expect(only('lib/stack.dart#Loud.shout'), const LineRange(27, 27));
      expect(only('lib/stack.dart#Halves.half'), const LineRange(29, 29));
    });

    test('a getter and its setter are one range each', () {
      expect(rangesOf(['lib/stack.dart#BoundedStack.top']).map((r) => r.$4), [
        const LineRange(17, 17),
        const LineRange(18, 18),
      ]);
    });

    test('refuses a file that is not there', () {
      for (final entry in [
        'lib/missing.dart',
        'lib/missing.dart#Name',
        '../outside.dart',
        '/abs/lib/stack.dart',
        'lib/stack.txt',
      ]) {
        expectRefusal(
          () => rangesOf([entry]),
          message:
              "$_testFile:7: oracle 'law' owns '$entry', but there is no "
              'Dart file',
          fix: 'name a .dart file of the package',
        );
      }
    });

    test('refuses a path outside the package, even one that can be read', () {
      final read = <String>[];
      for (final entry in [
        '../outside.dart',
        '/abs/lib/stack.dart',
        'lib/../../outside.dart',
        '../lib/stack.dart#BoundedStack',
      ]) {
        expectRefusal(
          () => ownedRanges(
            [
              OracleOwns(
                id: 'law',
                testFile: _testFile,
                line: 7,
                owns: [entry],
              ),
            ],
            (path) {
              read.add(path);
              return _stack;
            },
          ),
          message:
              "$_testFile:7: oracle 'law' owns '$entry', but there is no "
              'Dart file',
          fix: 'name a .dart file of the package',
        );
      }
      expect(read, isEmpty, reason: 'nothing outside the package is read');
    });

    test('refuses a #Name that the file does not declare', () {
      expectRefusal(
        () => rangesOf(['lib/stack.dart#Missing']),
        message:
            "$_testFile:7: oracle 'law' owns 'lib/stack.dart#Missing', "
            'but lib/stack.dart declares no Missing',
        fix:
            "name a declaration of lib/stack.dart: 'lib/stack.dart#Name' or "
            "'lib/stack.dart#Class.member'",
      );
    });

    test('refuses a #Class.member that the file does not declare', () {
      for (final symbol in [
        'BoundedStack.pop',
        'Missing.push',
        'twice.x',
        'BoundedStack.push.x',
      ]) {
        expectRefusal(
          () => rangesOf(['lib/stack.dart#$symbol']),
          message: 'but lib/stack.dart declares no $symbol',
          fix: 'name a declaration of lib/stack.dart',
        );
      }
    });
  });
}

void expectRefusal(
  void Function() body, {
  required String message,
  required String fix,
}) {
  expect(
    body,
    throwsA(
      isA<Refusal>()
          .having((r) => r.exitCode, 'exitCode', 2)
          .having((r) => r.message, 'message', contains(message))
          .having((r) => r.fix, 'fix', contains(fix))
          .having((r) => r.toString(), 'toString', contains('\nfix: ')),
    ),
  );
}
