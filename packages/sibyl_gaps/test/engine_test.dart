import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sibyl_gaps/sibyl_gaps.dart';
import 'package:sibyl_gaps/src/background.dart';
import 'package:test/test.dart';

// sibyl_gaps end to end on a copy of test/fixtures/gaps_package: the
// mutants dart_mutant 0.2.2 makes (expected_mutants.json) and the gaps the
// fixture was designed for, with the package put back afterwards.

const _fixture = 'test/fixtures/gaps_package';
const _oracleTest = 'test/shipping_test.dart';

void main() {
  late Directory temp;
  late String package;
  late String original;

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('sibyl_gaps_engine_');
    package = p.join(temp.path, 'gaps_package');
    final sibyl = p.normalize(p.absolute('..', 'sibyl'));
    for (final file in [
      'pubspec.yaml.tmpl',
      p.join('lib', 'shipping.dart.tmpl'),
    ]) {
      File(p.join(package, p.withoutExtension(file)))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          File(p.join(_fixture, file))
              .readAsStringSync()
              .replaceAll('SIBYL_PATH', sibyl),
        );
    }
    original = File(p.join(package, 'lib', 'shipping.dart')).readAsStringSync();
    final get = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: package);
    expect(get.exitCode, 0, reason: '${get.stdout}\n${get.stderr}');
  });

  tearDownAll(() => temp.deleteSync(recursive: true));

  Future<(int, String, String)> gaps(
    String oracle, [
    List<String> extra = const [],
  ]) async {
    File(p.join(package, _oracleTest))
      ..createSync(recursive: true)
      ..writeAsStringSync(oracle);
    final out = Directory(temp.path).createTempSync('out_').path;
    final stdout = StringBuffer();
    final stderr = StringBuffer();
    final code = await gapsMain(
      ['--package', package, '--out', out, ...extra],
      out: stdout,
      err: stderr,
    );
    // The package is as it was, and the driver is gone.
    expect(
      File(p.join(package, 'lib', 'shipping.dart')).readAsStringSync(),
      original,
    );
    expect(
      Directory(p.join(package, 'test', '.sibyl_gaps')).existsSync(),
      isFalse,
    );
    return (code, '$stdout\n$stderr', out);
  }

  String variant(String name) =>
      File(p.join(_fixture, 'variants', '$name.tmpl')).readAsStringSync();

  List<Map<String, Object?>> reported(String out) => [
    for (final mutant in parseReport(
      File(p.join(out, 'mutation.json')).readAsStringSync(),
    ))
      mutant.toJson(),
  ];

  final expected = jsonDecode(
    File(p.join(_fixture, 'expected_mutants.json')).readAsStringSync(),
  );

  test('a weakened oracle leaves the boundary mutants as gaps', () async {
    final (code, output, out) = await gaps(variant('weakened_test.dart'));
    expect(code, 1, reason: output);
    expect(
      [
        for (final line in LineSplitter.split(output))
          if (line.startsWith('sibyl_gaps: gap ')) line,
      ],
      [
        "sibyl_gaps: gap survived lib/shipping.dart:L5:C13 EqualityOperator '>=' -> '>' owners=shipping.free-threshold",
        "sibyl_gaps: gap survived lib/shipping.dart:L5:C16 NumberLiteral '5000' -> '5001' owners=shipping.free-threshold",
      ],
      reason: output,
    );
    expect(reported(out), expected);
    expect(output, contains('in a fresh isolate each'));
  });

  test('a failed PID rename leaves no temporary marker', () async {
    final log = p.join(temp.createTempSync().path, 'run.log');
    Directory('$log.pid').createSync();
    await expectLater(
      worker(log, (_) async => 0),
      throwsA(isA<FileSystemException>()),
    );
    expect(Directory('$log.pid').existsSync(), isTrue);
    expect(File('$log.pid.tmp').existsSync(), isFalse);
  });

  test('a forced condition tries examples it changes first', () async {
    // The first two mutants force free shipping, then paid shipping.
    // Only the second one needs to skip past the two paid examples.
    final trace = File(p.join(package, 'judges'));
    addTearDown(trace.deleteSync);
    final oracle = variant('weakened_test.dart')
        .replaceFirst(
          'import ',
          "import 'dart:async';\nimport 'dart:io';\nimport ",
        )
        .replaceFirst("=> observe('fee', shippingFee(total)),", r"""
{
  if (Zone.current[#sibylGapsMutant] == true) {
    File('judges').writeAsStringSync('$total\n', mode: FileMode.append);
  }
  observe('fee', shippingFee(total));
},""");
    final (code, output, _) = await gaps(oracle);
    expect(code, 1, reason: output);
    expect(trace.readAsLinesSync().take(2), ['0', '9000']);
  });

  test('a calibration alone cannot kill a boundary mutant', () async {
    final oracle = variant('weakened_test.dart')
        .replaceFirst('model: (total)', '''
    calibrations: [
      Calibration<int>(
        name: 'wrong fee',
        history: 5000,
        difference: '',
        driver: (_, observe) => observe('fee', 499),
      ),
    ],
    model: (total)''');
    final (code, output, _) = await gaps(oracle);
    expect(code, 1, reason: output);
    expect(output, contains('2 gap(s)'));
    final (bad, error, _) = await gaps(
      oracle.replaceFirst("observe('fee', 499)", "observe('fee', 0)"),
    );
    expect(bad, 2, reason: error);
    expect(error, contains('the baseline is red'));
  });

  test('a failing clean subset falls back to all owner tests', () async {
    // The full baseline passes only because the first example primes
    // state. It never calls shippingFee, so the copy omits it.
    final oracle = variant('weakened_test.dart')
        .replaceFirst('void main() {', 'void main() { var ready = false;')
        .replaceFirst("=> observe('fee', shippingFee(total)),", """
{
  if (total == 0) {
    ready = true;
    observe('fee', 499);
  } else {
    observe('fee', ready ? shippingFee(total) : -1);
  }
},""");
    final (code, output, _) = await gaps(oracle);
    expect(code, 1, reason: output);
    expect(output, contains('2 gap(s)'));
  });

  test('watch reports each gap once and gives the check exit code', () async {
    // Hold the reversed comparison until watch sees the earlier boundary gap.
    final resume = File(p.join(package, 'resume'));
    addTearDown(() {
      if (resume.existsSync()) resume.deleteSync();
    });
    final oracle = variant('weakened_test.dart')
        .replaceFirst('import ', "import 'dart:io';\nimport ")
        .replaceFirst('void main() {', '''
void main() {
  if (shippingFee(0) == 0 && shippingFee(9000) == 499) {
    while (!File('resume').existsSync()) {
      sleep(const Duration(milliseconds: 20));
    }
  }
''');
    File(p.join(package, _oracleTest))
      ..createSync(recursive: true)
      ..writeAsStringSync(oracle);
    final started = StringBuffer();
    expect(await gapsMain(['start', '--package', package], out: started), 0);
    final log = RegExp(' log=(.+)').firstMatch('$started')!.group(1)!;
    expect(p.basename(log), 'run.log');
    expect(p.basename(p.dirname(log)), startsWith('sibyl_gaps_run_'));
    addTearDown(() async {
      await gapsMain(['stop', '--log', log], out: StringBuffer());
      File(log).parent.deleteSync(recursive: true);
    });
    final events = StringBuffer();
    final args = ['watch', '--log', log];
    expect(await gapsMain(args, out: events), 0);
    expect('$events', contains('EqualityOperator'));
    expect('$events', isNot(contains('done exit=')));
    expect('$events', isNot(contains('NumberLiteral')));
    resume.createSync();
    for (var i = 0; i < 2; i++) {
      expect(await gapsMain(args, out: events), 0);
      if (events.toString().contains('done exit=')) break;
    }
    expect('gap survived'.allMatches('$events'), hasLength(2));
    expect('$events', contains('done exit=1'));
    final again = StringBuffer();
    expect(await gapsMain(args, out: again), 0);
    expect('$again', contains('no new events'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the strengthened oracle kills every mutant', () async {
    final (code, output, out) = await gaps(variant('strengthened_test.dart'), [
      '--only',
      'lib/shipping.dart',
    ]);
    expect(code, 0, reason: output);
    expect(
      output,
      contains(
        '0 gap(s), 0 outside-owned, 0 indeterminate, '
        '0 compile-error, 10 killed',
      ),
    );
    expect(reported(out), expected);
    expect(jsonDecode(File(p.join(out, 'plan.json')).readAsStringSync()), {
      'version': 1,
      'targets': [
        {
          'file': 'lib/shipping.dart',
          'tests': [_oracleTest],
        },
      ],
    });
  });

  test('reruns only reported gaps after their source lines move', () async {
    final (firstCode, firstOutput, previous) = await gaps(
      variant('weakened_test.dart'),
    );
    expect(firstCode, 1, reason: firstOutput);

    final before = original;
    final source = File(p.join(package, 'lib', 'shipping.dart'));
    original = '\n$before';
    source.writeAsStringSync(original);
    addTearDown(() {
      original = before;
      source.writeAsStringSync(before);
    });

    final (code, output, out) = await gaps(variant('strengthened_test.dart'), [
      '--gaps-of',
      previous,
    ]);
    expect(code, 0, reason: output);
    expect(output, contains('Reran 2 of 2 earlier gap(s).'));
    expect(output, contains('2 killed'));
    expect(reported(out).map((mutant) => (mutant['line'], mutant['column'])), [
      (6, 13),
      (6, 16),
    ]);
  });

  test('mutants that do not compile are compile errors', () async {
    // `dart test` indents the compiler's lines; they must still be read.
    final bump = File(p.join(package, 'lib', 'bump.dart'))
      ..writeAsStringSync("""
int bump(int? v) {
  final value = v;
  if (value == null) return 0;
  return _inc(value);
}

int _inc(int x) => x + 1;
""");
    addTearDown(bump.deleteSync);
    final (code, output, _) = await gaps(
      """
import 'package:sibyl/sibyl.dart';
import 'package:gaps_package/bump.dart';

void main() {
  oracleProperty<int?, int>(
    id: 'bump',
    law: const Law(
      statement: 'bump(null) is 0, bump(n) is n + 1',
      authority: 'test',
      limits: 'none',
    ),
    owns: const ['lib/bump.dart#bump'],
    examples: const [null, 0, 5],
    model: (v) => v == null ? 0 : v + 1,
    driver: (v, observe) => observe('bump', bump(v)),
    check: (v, os, e) =>
        differs('bump', actual: os.single.value, expected: e) ?? pass,
  );
}
""",
      ['--only', 'lib/bump.dart'],
    );
    expect(code, 0, reason: output);
    expect(
      output,
      contains(
        '0 gap(s), 0 outside-owned, 0 indeterminate, '
        '3 compile-error, 4 killed',
      ),
    );
  });

  test('a red baseline is refused with the failing test', () async {
    final red = variant('strengthened_test.dart')
        .replaceFirst('total < 5000 ? 499 : 0', 'total < 5000 ? 499 : 1');
    expect(red, isNot(variant('strengthened_test.dart')));
    final (code, output, _) = await gaps(red);
    expect(code, 2, reason: output);
    expect(output, contains('the baseline is red'));
  });

  test('an owner with no mutable sites still has to pass', () async {
    final marker = File(p.join(package, 'lib', 'marker.dart'))
      ..writeAsStringSync('class Marker {}');
    addTearDown(marker.deleteSync);
    final red = variant('strengthened_test.dart')
        .replaceFirst('lib/shipping.dart#shippingFee', 'lib/marker.dart#Marker')
        .replaceFirst('total < 5000 ? 499 : 0', 'total < 5000 ? 499 : 1');
    final (code, output, _) = await gaps(red, ['--only', 'lib/marker.dart']);
    expect(output, contains('0 mutant(s)'));
    expect(code, 2, reason: output);
    expect(output, contains('the baseline is red'));
  });

  test('an initializer-only run still refuses a red baseline', () async {
    final initializer = File(p.join(package, 'lib', 'constant.dart'))
      ..writeAsStringSync('const value = 5;\n');
    addTearDown(initializer.deleteSync);
    final red = variant('strengthened_test.dart')
        .replaceFirst(
          'lib/shipping.dart#shippingFee',
          'lib/constant.dart#value',
        )
        .replaceFirst('total < 5000 ? 499 : 0', 'total < 5000 ? 499 : 1');
    expect(red, contains('lib/constant.dart#value'));
    final (code, output, _) = await gaps(red);
    expect(code, 2, reason: output);
    expect(output, contains('the baseline is red'));
  });

  /// The strengthened oracle with [tests] added to its `main`: owner tests
  /// of `shipping.free-threshold` that count their declarations in a file
  /// (`count`), so they can change from one run to the next.
  String counting(String tests) {
    final counter = p.join(
      Directory(temp.path).createTempSync('counter_').path,
      'count',
    );
    return variant('strengthened_test.dart')
        .replaceFirst(
          "import 'package:sibyl/sibyl.dart';",
          "import 'dart:io';\n\nimport 'package:sibyl/sibyl.dart';\n"
              "import 'package:test/test.dart' show test;",
        )
        .replaceFirst(
          'void main() {',
          'void main() {\n'
              "  final file = File('$counter');\n"
              '  final count = file.existsSync() '
              '? int.parse(file.readAsStringSync()) : 0;\n'
              r"  file.writeAsStringSync('${count + 1}');"
              '\n'
              '$tests',
        );
  }

  test('--no-mutants runs once and its report cannot seed a rerun', () async {
    final oracle = counting("  if (count > 0) throw StateError('ran twice');");
    final (code, output, out) = await gaps(oracle, [
      '--no-mutants',
      '--gaps-of',
      'ignored',
    ]);
    expect(code, 0, reason: output);
    expect(output, contains('Mutation coverage was not tested'));
    expect(reported(out), isEmpty);
    expect(
      File(p.join(out, 'summary.md')).readAsStringSync(),
      contains('--no-mutants'),
    );
    final (rerun, error, _) = await gaps(oracle, ['--gaps-of', out]);
    expect(rerun, 2);
    expect(error, contains('ran with --no-mutants'));
  });

  test('a baseline whose tests change between runs is refused', () async {
    // Skipped from the second run on: two green runs that differ.
    final (code, output, _) = await gaps(
      counting(
        "  test('shipping.free-threshold later skipped', () {}, "
        "skip: count >= 1 ? 'skipped' : null);\n",
      ),
    );
    expect(code, 2, reason: output);
    expect(
      output,
      contains(
        'the baseline is unstable: runs 1 and 2 are green and differ '
        '(only in run 1: shipping.free-threshold later skipped success; '
        'only in run 2: shipping.free-threshold later skipped skipped)',
      ),
    );
  });

  test('a baseline that turns red between mutants is refused', () async {
    final (code, output, _) = await gaps(
      counting(
        "  test('shipping.free-threshold breaks', () {\n"
        "    if (count >= 2) throw StateError('broke after two runs');\n"
        '  });\n',
      ),
    );
    expect(code, 2, reason: output);
    expect(output, contains('the baseline is unstable: run 1 was green and '));
    expect(output, contains('broke after two runs'));
  });

  test('a skipped owner test is not run', () async {
    final (code, output, _) = await gaps(
      counting(
        "  test('shipping.free-threshold skipped', () {\n"
        "    throw StateError('a skipped test ran');\n"
        "  }, skip: 'not now');\n",
      ),
    );
    expect(code, 0, reason: output);
  });

  test('an oracle that cannot run in a spawned isolate runs in the root '
      'isolate', () async {
    // Like an oracle that needs the Flutter test binding ("UI actions are
    // only available on root isolate").
    final rooted = variant('weakened_test.dart')
        .replaceFirst(
          "import 'package:sibyl/sibyl.dart';",
          "import 'dart:isolate';\n\nimport 'package:sibyl/sibyl.dart';\n"
              "import 'package:test/test.dart' show setUpAll;",
        )
        .replaceFirst(
          'void main() {',
          'void main() {\n'
              '  setUpAll(() {\n'
              "    if (Isolate.current.debugName == 'sibyl_gaps mutant') {\n"
              "      throw StateError('only on the root isolate');\n"
              '    }\n'
              '  });',
        );
    final (code, output, out) = await gaps(rooted);
    expect(code, 1, reason: output);
    expect(output, contains('mutants run in the root isolate'));
    expect(output, contains('only on the root isolate'));
    expect(output, contains('baseline re-checked after each kill'));
    expect(
      [
        for (final line in LineSplitter.split(output))
          if (line.startsWith('sibyl_gaps: gap ')) line,
      ],
      hasLength(2),
      reason: output,
    );
    expect(reported(out), expected);
  });
}
