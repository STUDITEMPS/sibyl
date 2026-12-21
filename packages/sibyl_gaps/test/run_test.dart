import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sibyl_gaps/sibyl_gaps.dart';
import 'package:test/test.dart';

const _dart = '/sdk/flutter/bin/cache/dart-sdk/bin/dart';
const _plainDart = '/opt/dart-sdk/bin/dart';

const _source = '''
int fee(int total) {
  if (total >= 5000) {
    return 0;
  }
  return 499;
}
''';

const _oracle = '''
void main() {
  oracleProperty(id: 'law', owns: const ['lib/fee.dart#fee']);
}
''';

void main() {
  group('testCommandFor', () {
    const flutterPubspec = 'dependencies:\n  flutter:\n    sdk: flutter\n';

    test('a Dart package runs the resolved Dart', () {
      expect(
        testCommandFor(
          pubspec: 'name: x\n',
          flutterRootOption: null,
          environment: const {'FLUTTER_ROOT': '/env/flutter'},
          dartExecutable: _dart,
        ),
        [_dart, 'test'],
      );
    });

    test('a Flutter package resolves flutter from FLUTTER_ROOT', () {
      expect(
        testCommandFor(
          pubspec: flutterPubspec,
          flutterRootOption: null,
          environment: const {'FLUTTER_ROOT': '/env/flutter'},
          dartExecutable: _dart,
        ),
        [p.join('/env/flutter', 'bin', 'flutter'), 'test'],
      );
    });

    test('a Flutter package resolves flutter from the Dart path', () {
      expect(
        testCommandFor(
          pubspec: flutterPubspec,
          flutterRootOption: null,
          environment: const {},
          dartExecutable: _dart,
        ),
        [p.join('/sdk/flutter', 'bin', 'flutter'), 'test'],
      );
    });

    test('--flutter-root wins over FLUTTER_ROOT and the Dart path', () {
      expect(
        testCommandFor(
          pubspec: flutterPubspec,
          flutterRootOption: '/option/flutter',
          environment: const {'FLUTTER_ROOT': '/env/flutter'},
          dartExecutable: _dart,
        ),
        [p.join('/option/flutter', 'bin', 'flutter'), 'test'],
      );
    });

    test('a Flutter package without a known Flutter SDK is refused', () {
      expect(
        () => testCommandFor(
          pubspec: flutterPubspec,
          flutterRootOption: null,
          environment: const {},
          dartExecutable: _plainDart,
        ),
        throwsA(
          isA<Refusal>()
              .having((r) => r.exitCode, 'exitCode', 2)
              .having((r) => r.fix, 'fix', contains('--flutter-root')),
        ),
      );
    });
  });

  group('gapsMain', () {
    late Directory package;
    late String out;

    setUp(() {
      final temp = Directory.systemTemp.createTempSync('sibyl_gaps_run_');
      package = Directory(p.join(temp.path, 'pkg'));
      out = p.join(temp.path, 'out');
      for (final (path, content) in [
        ('pubspec.yaml', 'name: pkg\n'),
        ('lib/fee.dart', _source),
        ('lib/other.dart', 'int other() => 1;\n'),
        ('test/fee_test.dart', _oracle),
      ]) {
        File(p.join(package.path, path))
          ..createSync(recursive: true)
          ..writeAsStringSync(content);
      }
    });

    tearDown(() => package.parent.deleteSync(recursive: true));

    Future<(int, String, String)> gaps([List<String> extra = const []]) async {
      final stdout = StringBuffer();
      final stderr = StringBuffer();
      final code = await gapsMain(
        ['--package', package.path, '--out', out, ...extra],
        environment: const {},
        dartExecutable: _dart,
        out: stdout,
        err: stderr,
      );
      return (code, '$stdout', '$stderr');
    }

    test('a Flutter SDK that is not there exits 2', () async {
      File(p.join(package.path, 'pubspec.yaml')).writeAsStringSync(
        'name: pkg\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      final missing = p.join(package.parent.path, 'no_flutter');
      final stdout = StringBuffer();
      final stderr = StringBuffer();
      final code = await gapsMain(
        ['--package', package.path, '--out', out, '--flutter-root', missing],
        environment: const {},
        dartExecutable: _dart,
        out: stdout,
        err: stderr,
      );
      expect(code, 2);
      expect(
        '$stderr',
        contains(
          'sibyl_gaps: refused: cannot start '
          '${p.join(missing, 'bin', 'flutter')}',
        ),
      );
      expect('$stderr', contains('fix: check --flutter-root and FLUTTER_ROOT'));
    });

    test('--only of a file no oracle owns exits 2', () async {
      final (code, _, stderr) = await gaps(['--only', 'lib/other.dart']);
      expect(code, 2);
      expect(stderr, contains('no oracle owns lib/other.dart'));
      expect(
        stderr,
        contains('fix: pass one of the owned files: lib/fee.dart'),
      );
    });

    test('--gaps-of needs a completed report from this package', () async {
      final previous = Directory.systemTemp.createTempSync('sibyl_old_gaps_');
      addTearDown(() => previous.deleteSync(recursive: true));
      final (missing, _, missingError) = await gaps([
        '--gaps-of',
        previous.path,
      ]);
      expect(missing, 2);
      expect(missingError, contains('has no readable gaps.json'));

      File(p.join(previous.path, 'gaps.json')).writeAsStringSync(
        '{"version": 1, "package": "another-package", "gaps": []}',
      );
      final (foreign, _, foreignError) = await gaps([
        '--gaps-of',
        previous.path,
      ]);
      expect(foreign, 2);
      expect(foreignError, contains('is a report of another-package'));
    });

    test('a bad owns: exits 2', () async {
      File(p.join(package.path, 'test/fee_test.dart')).writeAsStringSync(
        "void main() { oracleProperty(id: 'law', owns: const ['lib/no.dart']); }",
      );
      final (code, _, stderr) = await gaps();
      expect(code, 2);
      expect(stderr, contains("owns 'lib/no.dart'"));
    });

    test('a directory in owns names the offending entry', () async {
      File(p.join(package.path, 'test/fee_test.dart'))
          .writeAsStringSync(_oracle.replaceFirst('lib/fee.dart#fee', 'lib/'));
      final (code, _, stderr) = await gaps();
      expect(code, 2);
      expect(stderr, contains("owns 'lib/', which names a directory"));
    });

    test('a directory without a pubspec exits 2', () async {
      File(p.join(package.path, 'pubspec.yaml')).deleteSync();
      final (code, _, stderr) = await gaps();
      expect(code, 2);
      expect(stderr, contains('has no pubspec.yaml'));
    });

    test('a missing --package exits 2 with the usage', () async {
      final stderr = StringBuffer();
      final code = await gapsMain(const [], err: stderr, out: StringBuffer());
      expect(code, 2);
      expect('$stderr', contains('--package'));
    });
  });
}
