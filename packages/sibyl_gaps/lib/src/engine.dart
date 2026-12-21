import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sibyl_gaps/src/background.dart';
import 'package:sibyl_gaps/src/driver_source.dart';
import 'package:sibyl_gaps/src/errors.dart';
import 'package:sibyl_gaps/src/owns.dart';
import 'package:sibyl_gaps/src/plan.dart';
import 'package:sibyl_gaps/src/report.dart';
import 'package:sibyl_gaps/src/schemata.dart';

/// The seed every campaign of a run uses, so every mutant meets the
/// same histories.
const gapsSeed = 20261210;

/// What a run measured, for the summary line.
final class RunStats() {
  int generated = 0;
  int outsideOwned = 0;
  int builtIn = 0;
  int oneByOne = 0;
  int compileErrors = 0;
  int starts = 0;
  String mode = '?';
  final Stopwatch total = Stopwatch();
  final Stopwatch inDriver = Stopwatch();
  final Stopwatch inOneByOne = Stopwatch();

  String describe() =>
      '$generated mutant(s) in owned ranges '
      '($outsideOwned outside owned ranges not generated), $builtIn built in '
      'and judged in $starts start(s) of the test runner '
      '(${_s(inDriver)}, mutants in a fresh ${mode == 'isolate' ? 'isolate each' : 'root isolate, baseline re-checked after each kill'}), '
      '$oneByOne one by one (${_s(inOneByOne)}), $compileErrors do not '
      'compile; ${_s(total)} in all';

  static String _s(Stopwatch watch) =>
      '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)}s';
}

/// One mutant of the run with what judges it.
final class _Job(
  final String file,
  final SourceMutant mutant,
  final String key,
  final Map<int, Set<String>> owners,
) {
  String? status;

  String get milestone =>
      'sibyl_gaps: provisional gap survived '
      '$file:L${mutant.line}:C${mutant.column} ${mutant.mutator} '
      'owners=${owners.values.expand((ids) => ids).toSet().join(',')}';
}

List<Map<String, Object>> _encodeOwners(Map<int, Set<String>> owners) => [
  for (final entry in owners.entries)
    {'suite': entry.key, 'ids': entry.value.toList()},
];

/// Mutation tests the owned ranges of [plan] with the mutants built in, in
/// as few starts of the test runner as it takes, and returns every mutant
/// with its status.
///
/// The mutants of [fileMutants] are made, only in owned ranges. A mutant that cannot be built in (an initializer, a part
/// file, or a function that does not compile with copies) gets a start of
/// the test runner of its own. Every file is put back before this returns,
/// and on the next run when a run was killed.
Future<List<Mutant>> runMutants({
  required String package,
  required MutantPlan plan,
  required List<OwnedRange> owned,
  required List<String> testCommand,
  required bool flutter,
  required String outPath,
  required StringSink err,
  required Map<String, String> environment,
  bool noMutants = false,
  List<OracleOwns> baselineOracles = const [],
  Set<String>? selectedKeys,
  Set<String>? unmatchedKeys,
  RunStats? stats,
}) async {
  final run = stats ?? RunStats();
  run.total.start();
  final work = Directory(p.join(package, '.dart_tool', 'sibyl_gaps'));
  work.createSync(recursive: true);
  final packageName = _packageName(package);

  final sources = <String, String>{};
  final jobs = <_Job>[];
  // File selections include laws even when they have no mutable sites.
  // A keyed rerun adds only the suites and laws of matching jobs below.
  final suites = {for (final oracle in baselineOracles) oracle.testFile}
      .toList();
  var nextId = 0;
  for (final target in plan.targets) {
    final source = File(p.join(package, target.file)).readAsStringSync();
    sources[target.file] = source;
    if (noMutants) continue;
    final ranges = [
      for (final range in owned)
        if (range.file == target.file) range,
    ];
    final all = fileMutants(source, keep: (_) => true);
    final mutants = fileMutants(
      source,
      keep: (line) => ranges.any((range) => range.contains(target.file, line)),
      firstId: nextId,
    );
    nextId += mutants.length;
    final lines = source.split(RegExp(r'\r\n?|\n'));
    final occurrences = <String, int>{};
    run.outsideOwned += all.length - mutants.length;
    for (final mutant in mutants) {
      final line = lines[mutant.line - 1];
      final anchor = jsonEncode([
        target.file,
        line.trim(),
        mutant.column - (line.length - line.trimLeft().length),
        mutant.mutator,
        source.substring(mutant.offset, mutant.end),
        mutant.replacement,
      ]);
      final occurrence = occurrences.update(
        anchor,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
      final key = '$anchor#$occurrence';
      if (selectedKeys != null && !selectedKeys.contains(key)) continue;
      unmatchedKeys?.remove(key);
      run.generated++;
      final owners = <int, Set<String>>{};
      for (final range in ranges) {
        if (range.contains(target.file, mutant.line)) {
          final index = _indexOf(suites, range.testFile);
          (owners[index] ??= {}).add(range.id);
        }
      }
      jobs.add(_Job(target.file, mutant, key, owners));
    }
  }
  if (!noMutants) {
    err.writeln(
      'sibyl_gaps: ${jobs.length} mutant(s) in owned ranges of '
      '${plan.files.join(' ')} (${run.outsideOwned} outside owned ranges '
      'not generated)',
    );
  }

  // IDs are local to a suite. A copy may own a different source file.
  final baselineOwners = <int, Set<String>>{};
  for (final oracle in baselineOracles) {
    (baselineOwners[suites.indexOf(oracle.testFile)] ??= {}).add(oracle.id);
  }
  for (final job in jobs) {
    for (final entry in job.owners.entries) {
      (baselineOwners[entry.key] ??= {}).addAll(entry.value);
    }
  }
  final log = backgroundLog;
  final excluded = <String, Set<int>>{
    for (final file in plan.files) file: <int>{},
  };
  final driverDir = Directory(p.join(package, 'test', '.sibyl_gaps'));
  final driverPath = p.join(driverDir.path, 'driver_test.dart');
  final jobsPath = p.join(work.path, 'jobs.json');
  final resultsPath = p.join(work.path, 'results.jsonl');
  String? mode;
  int? limitMs;
  final baseline = _Baseline();
  final oneByOne = <_Job>[];
  try {
    for (var attempt = 1; ; attempt++) {
      final schemata = <String, Schemata>{};
      for (final file in jobs.map((job) => job.file).toSet()) {
        schemata[file] = buildSchemata(sources[file]!, [
          for (final job in jobs)
            if (job.file == file) job.mutant,
        ], exclude: excluded[file]!);
      }
      final pending = [
        for (final job in jobs)
          if (job.status == null &&
              schemata[job.file]!.builtIn.contains(job.mutant.id))
            job,
      ];
      if (pending.isEmpty) {
        if (suites.isEmpty || mode != null) break;
        // A selection of initializers or part files still needs a baseline
        // before any mutant is run in a separate process.
        restoreBackups(package);
      } else {
        _install(package, schemata);
      }
      _writeDriver(
        package: package,
        packageName: packageName,
        flutter: flutter,
        files: [
          for (final entry in schemata.entries)
            if (entry.value.builtIn.isNotEmpty) entry.key,
        ],
        suites: suites,
        driverDir: driverDir,
        driverPath: driverPath,
        jobsPath: jobsPath,
        resultsPath: resultsPath,
      );
      File(jobsPath).writeAsStringSync(
        jsonEncode({
          'noMutants': noMutants,
          'mode': mode,
          'limitMs': limitMs,
          'baselineOwners': _encodeOwners(baselineOwners),
          'log': ?log,
          'mutants': [
            for (final job in pending)
              {
                'id': job.mutant.id,
                'owners': _encodeOwners(job.owners),
                if (log != null) 'milestone': job.milestone,
              },
          ],
        }),
      );
      if (File(resultsPath).existsSync()) File(resultsPath).deleteSync();

      run.starts++;
      run.inDriver.start();
      final started = await _startDriver(
        testCommand: testCommand,
        driverPath: driverPath,
        package: package,
        environment: environment,
        resultsPath: resultsPath,
        stallLimit: Duration(milliseconds: (limitMs ?? 60000) + 30000),
      );
      run.inDriver.stop();
      final events = _readEvents(resultsPath);
      final byId = {for (final job in pending) job.mutant.id: job};
      int? inFlight;
      for (final event in events) {
        switch (event) {
          case {'e': 'mode', 'mode': final String m}:
            mode = m;
            if (m == 'root') {
              err.writeln(
                'sibyl_gaps: mutants run in the root isolate: '
                '${event['why']}',
              );
            }
          case {'e': 'limit', 'ms': final int ms}:
            limitMs = ms;
          case {'e': 'baseline'}:
            baseline.check(event, rootMode: mode == 'root');
          case {'e': 'start', 'id': final int id}:
            inFlight = id;
          case {'e': 'done', 'id': final int id, 'status': final String s}:
            byId[id]?.status = s;
            inFlight = null;
        }
      }
      if (mode != null) run.mode = mode;
      if (events.any((event) => event['e'] == 'end')) {
        if (pending.isEmpty) break;
        continue;
      }
      if (inFlight != null) {
        // The process died or stalled on this mutant: it ended the run of
        // the tests, as a failing test would have.
        byId[inFlight]!.status = started.stalled ? timeout : killed;
        err.writeln(
          'sibyl_gaps: mutant ${byId[inFlight]!.mutant.id} '
          '${started.stalled ? 'stalled' : 'ended the test process'}; '
          'starting again with the rest',
        );
        continue;
      }
      final (:own, :functions) = _compileErrors(
        started.output,
        schemata.keys.toList(),
        schemata,
      );
      if ((own.isEmpty && functions.isEmpty) || attempt > 6) {
        throw InternalError(
          'the driver ended without a result (exit code '
          '${started.exitCode}):\n${_tail(started.output)}',
        );
      }
      // A mutant whose own copy does not compile is a CompileError. The
      // mutants of a function whose original code no longer compiles next
      // to the copies get a start of the test runner of their own.
      for (final job in jobs) {
        final id = job.mutant.id;
        if (own.contains(id)) {
          job.status = compileError;
          run.compileErrors++;
        }
        if (own.contains(id) || functions.contains(id)) {
          excluded[job.file]!.add(id);
        }
      }
    }
    run.builtIn = jobs.where((job) => job.status != null).length;

    // What is left could not be built in: a start of its own each.
    for (final job in jobs) {
      if (job.status == null) oneByOne.add(job);
    }
    run
      ..oneByOne = oneByOne.length
      ..inOneByOne.start();
    for (final job in oneByOne) {
      restoreBackups(package);
      _backup(package, job.file);
      File(p.join(package, job.file))
          .writeAsStringSync(job.mutant.applyTo(sources[job.file]!));
      job.status = await _runOne(
        testCommand: testCommand,
        tests: [for (final index in job.owners.keys) suites[index]],
        package: package,
        environment: environment,
        file: job.file,
      );
      if (job.status == survived && log != null) {
        File(log)
            .writeAsStringSync('${job.milestone}\n', mode: FileMode.append);
      }
      if (job.status == compileError) run.compileErrors++;
    }
    run.inOneByOne.stop();
  } finally {
    restoreBackups(package);
    if (driverDir.existsSync()) driverDir.deleteSync(recursive: true);
    for (final path in [jobsPath, resultsPath]) {
      if (File(path).existsSync()) File(path).deleteSync();
    }
    run.total.stop();
  }

  final mutants = [
    for (final job in jobs)
      Mutant(
        file: job.file,
        line: job.mutant.line,
        column: job.mutant.column,
        endLine: _lineColumn(sources[job.file]!, job.mutant.end).$1,
        endColumn: _lineColumn(sources[job.file]!, job.mutant.end).$2,
        mutatorName: job.mutant.mutator,
        replacement: job.mutant.replacement,
        status: job.status!,
        key: job.key,
        original: sources[job.file]!.substring(
          job.mutant.offset,
          job.mutant.end,
        ),
      ),
  ];
  File(p.join(outPath, 'mutation.json'))
      .writeAsStringSync(_mutationReport(plan.files, sources, mutants));
  if (!noMutants) err.writeln('sibyl_gaps: ${run.describe()}');
  return mutants;
}

int _indexOf(List<String> list, String value) {
  final index = list.indexOf(value);
  if (index >= 0) return index;
  list.add(value);
  return list.length - 1;
}

String _packageName(String package) {
  final pubspec = File(p.join(package, 'pubspec.yaml')).readAsStringSync();
  final match = RegExp(
    r'^name:\s*([\w]+)',
    multiLine: true,
  ).firstMatch(pubspec);
  if (match == null) {
    throw Refusal(
      '$package/pubspec.yaml has no name',
      fix: 'give the package a name',
    );
  }
  return match.group(1)!;
}

Directory _backups(String package) =>
    Directory(p.join(package, '.dart_tool', 'sibyl_gaps', 'backup'));

/// Puts back every file that a run changed and did not put back (a killed
/// run leaves its backups).
void restoreBackups(String package) {
  final dir = _backups(package);
  if (!dir.existsSync()) return;
  for (final entity in dir.listSync(recursive: true)) {
    if (entity is! File) continue;
    final relative = p.relative(entity.path, from: dir.path);
    entity.copySync(p.join(package, relative));
    entity.deleteSync();
  }
  dir.deleteSync(recursive: true);
}

void _backup(String package, String file) {
  final backup = File(p.join(_backups(package).path, file));
  if (backup.existsSync()) return;
  backup.parent.createSync(recursive: true);
  File(p.join(package, file)).copySync(backup.path);
}

void _install(String package, Map<String, Schemata> schemata) {
  for (final MapEntry(key: file, value: built) in schemata.entries) {
    _backup(package, file);
    File(p.join(package, file)).writeAsStringSync(built.source);
  }
}

void _writeDriver({
  required String package,
  required String packageName,
  required bool flutter,
  required List<String> files,
  required List<String> suites,
  required Directory driverDir,
  required String driverPath,
  required String jobsPath,
  required String resultsPath,
}) {
  driverDir.createSync(recursive: true);
  String relative(String path) => p.posix.joinAll(
    p.split(p.relative(p.join(package, path), from: driverDir.path)),
  );
  driverDir
      .childFile('driver_test.dart')
      .writeAsStringSync(
        driverSource(
          flutter: flutter,
          targets: [
            for (final file in files)
              'package:$packageName/${p.posix.relative(file, from: 'lib')}',
          ],
          suites: [
            for (final suite in suites)
              DriverSuite(
                import: relative(suite),
                config: flutter ? _config(package, suite)?.let(relative) : null,
              ),
          ],
          jobsPath: jobsPath,
          resultsPath: resultsPath,
          baselineEvery: 25,
        ),
      );
}

/// The `flutter_test_config.dart` that `flutter test` wraps [testFile] in:
/// the nearest one from its directory up to the package root.
String? _config(String package, String testFile) {
  var dir = p.posix.dirname(testFile);
  while (true) {
    final candidate = p.posix.join(dir, 'flutter_test_config.dart');
    if (File(p.join(package, candidate)).existsSync()) return candidate;
    if (dir == '.' || dir.isEmpty) return null;
    dir = p.posix.dirname(dir);
  }
}

final class const _Started(
  final int exitCode,
  final String output, {
  required final bool stalled,
});

/// Starts the driver and waits for it. Kills it when [resultsPath] has not
/// grown for [stallLimit] after its first event: a mutant that loops in the
/// root isolate, or a process that hangs.
Future<_Started> _startDriver({
  required List<String> testCommand,
  required String driverPath,
  required String package,
  required Map<String, String> environment,
  required String resultsPath,
  required Duration stallLimit,
}) async {
  final process = await _start(
    testCommand,
    [driverPath],
    workingDirectory: package,
    environment: {
      ...environment,
      'SIBYL_SEED': '$gapsSeed',
      'HEGEL_DATABASE': '0',
    },
  );
  final output = StringBuffer();
  final done = Future.wait([
    process.stdout.transform(utf8.decoder).forEach(output.write),
    process.stderr.transform(utf8.decoder).forEach(output.write),
  ]);
  var stalled = false;
  var lastLength = -1;
  var lastChange = DateTime.now();
  final watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
    final file = File(resultsPath);
    final length = file.existsSync() ? file.lengthSync() : 0;
    if (length != lastLength) {
      lastLength = length;
      lastChange = DateTime.now();
    } else if (length > 0 &&
        DateTime.now().difference(lastChange) > stallLimit) {
      stalled = true;
      process.kill(ProcessSignal.sigkill);
    }
  });
  final exitCode = await runnerExit(process);
  watchdog.cancel();
  await done;
  checkStopped();
  return _Started(exitCode, output.toString(), stalled: stalled);
}

List<Map<String, Object?>> _readEvents(String path) {
  final file = File(path);
  if (!file.existsSync()) return const [];
  return [
    for (final line in file.readAsLinesSync())
      if (line.trim().isNotEmpty) jsonDecode(line) as Map<String, Object?>,
  ];
}

/// The mutants that the compile errors in [output] lie in, over every
/// file of [schemata]. See [compileErrorsIn].
({Set<int> own, Set<int> functions}) _compileErrors(
  String output,
  List<String> files,
  Map<String, Schemata> schemata,
) {
  final own = <int>{};
  final functions = <int>{};
  for (final file in files) {
    final found = compileErrorsIn(
      output,
      schemata[file]!,
      (path) => path == file || path.endsWith('/$file'),
    );
    own.addAll(found.own);
    functions.addAll(found.functions);
  }
  return (own: own, functions: functions);
}

/// One start of the test runner on the mutant now in the package: Killed
/// when a test fails, CompileError when [file] does not compile, Timeout
/// after 2 minutes.
Future<String> _runOne({
  required List<String> testCommand,
  required List<String> tests,
  required String package,
  required Map<String, String> environment,
  required String file,
}) async {
  final process = await _start(
    testCommand,
    ['--fail-fast', ...tests],
    workingDirectory: package,
    environment: {
      ...environment,
      'SIBYL_SEED': '$gapsSeed',
      'HEGEL_DATABASE': '0',
    },
  );
  final output = StringBuffer();
  final done = Future.wait([
    process.stdout.transform(utf8.decoder).forEach(output.write),
    process.stderr.transform(utf8.decoder).forEach(output.write),
  ]);
  final exit = await runnerExit(process).timeout(
    const Duration(minutes: 2),
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  await done;
  checkStopped();
  if (exit == -1) return timeout;
  if (exit == 0) return survived;
  final compile = compileErrorLine.allMatches(output.toString()).any((match) {
    final path = match.group(1)!.replaceAll(r'\', '/');
    return path == file || path.endsWith('/$file');
  });
  return compile ? compileError : killed;
}

/// [mutants] as a report in the mutation-testing-elements schema that
/// [parseReport] reads.
String _mutationReport(
  List<String> files,
  Map<String, String> sources,
  List<Mutant> mutants,
) {
  final report = {
    'schemaVersion': '1',
    'thresholds': {'high': 80, 'low': 60},
    'files': {
      for (final file in files)
        file: {
          'language': 'dart',
          'source': sources[file] ?? '',
          'mutants': [
            for (final (index, mutant) in mutants.indexed)
              if (mutant.file == file)
                {
                  'id': '$index',
                  'mutatorName': mutant.mutatorName,
                  'replacement': mutant.replacement,
                  'status': mutant.status,
                  'location': {
                    'start': {'line': mutant.line, 'column': mutant.column},
                    'end': {'line': mutant.endLine, 'column': mutant.endColumn},
                  },
                },
          ],
        },
    },
  };
  return '${const JsonEncoder.withIndent('  ').convert(report)}\n';
}

/// The 1-based line and column of [offset] in [source].
(int, int) _lineColumn(String source, int offset) {
  final before = source.substring(0, offset);
  final lineStart = before.lastIndexOf('\n') + 1;
  return ('\n'.allMatches(before).length + 1, offset - lineStart + 1);
}

String _tail(String text, {int lines = 40}) {
  final all = LineSplitter.split(text.trimRight()).toList();
  return all.skip(all.length > lines ? all.length - lines : 0).join('\n');
}

extension<T extends Object> on T {
  R let<R>(R Function(T value) f) => f(this);
}

extension on Directory {
  File childFile(String name) => File(p.join(path, name));
}

/// Starts [testCommand] with [args]. Throws a [Refusal] when it cannot be
/// started, such as a `flutter` below a wrong `--flutter-root` or
/// `FLUTTER_ROOT`.
Future<Process> _start(
  List<String> testCommand,
  List<String> args, {
  required String workingDirectory,
  required Map<String, String> environment,
}) async {
  try {
    checkStopped();
    return await Process.start(
      testCommand.first,
      [...testCommand.sublist(1), ...args],
      workingDirectory: workingDirectory,
      environment: environment,
    );
  } on ProcessException catch (error) {
    throw Refusal(
      'cannot start ${testCommand.first}: ${error.message}',
      fix:
          'check --flutter-root and FLUTTER_ROOT: the Flutter SDK they name '
          'must have bin/flutter',
    );
  }
}

/// The runs of the owner tests on unchanged code, at the start and between
/// mutants: the first must be green, and every later one green with the
/// same tests and outcomes.
final class _Baseline() {
  List<String>? _first;
  int _runs = 0;

  /// Throws a [Refusal] when the run of [event] is red, or differs from the
  /// first run.
  void check(Map<String, Object?> event, {required bool rootMode}) {
    _runs++;
    final outcomes = [
      for (final outcome in event['outcomes'] as List? ?? const []) '$outcome',
    ];
    const fix =
        'make the owner tests pass on unchanged code, with the same tests '
        'and outcomes every time, before looking for gaps';
    if (event['ok'] != true || outcomes.isEmpty) {
      final what = event['ok'] != true
          ? '${event['by']} fails on unchanged code (${event['error']})'
          : 'it ran no owner test';
      if (_first == null) {
        throw Refusal('the baseline is red: $what', fix: fix);
      }
      throw Refusal(
        'the baseline is unstable: run 1 was green and run $_runs is red: '
        '$what${rootMode && _runs > 2 ? '. Mutants run in the root isolate, so a mutant may have left state behind' : ''}',
        fix: fix,
      );
    }
    final first = _first ??= outcomes;
    if (first.join('\n') != outcomes.join('\n')) {
      final onlyFirst = first.where((o) => !outcomes.contains(o));
      final onlyThis = outcomes.where((o) => !first.contains(o));
      throw Refusal(
        'the baseline is unstable: runs 1 and $_runs are green and differ '
        '(only in run 1: ${onlyFirst.join('; ')}; only in run $_runs: '
        '${onlyThis.join('; ')})',
        fix: fix,
      );
    }
  }
}
