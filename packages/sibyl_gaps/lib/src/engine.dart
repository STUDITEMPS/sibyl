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
  String? replay;
  int testsStarted = 0;
  int testsTotal = 0;
  final completed = <(int, String)>{};
  int spentMs = 0;
  bool broad = false;
  String? confirm;

  void finish(String verdict) {
    confirm = null;
    if (verdict == 'Broaden') {
      if (broad) {
        throw const Refusal(
          'the baseline is unstable: the owner tests failed on unchanged code',
          fix: 'make the owner tests pass independently of calibrations',
        );
      }
      broad = true;
    } else {
      status = verdict;
      if (verdict != timeout) completed.clear();
    }
  }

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
  final baseline = _Baseline();
  var standalone = false;
  try {
    for (var attempt = 1; ; attempt++) {
      // Confirm each distinct root-mode or standalone subset in a clean
      // process. No state from a failing mutant can reach that process.
      final check = jobs.where((job) => job.confirm != null).firstOrNull;
      final confirmation = check?.confirm;
      final schemata = <String, Schemata>{};
      if (!standalone && check == null) {
        for (final file in jobs.map((job) => job.file).toSet()) {
          schemata[file] = buildSchemata(sources[file]!, [
            for (final job in jobs)
              if (job.file == file) job.mutant,
          ], exclude: excluded[file]!);
        }
      }
      final bodies = {
        for (final built in schemata.values)
          for (final (_, ids) in built.originals)
            for (final id in ids) id: ids.first,
      };
      final pending = [
        for (final job in jobs)
          if (job.status == null && bodies.containsKey(job.mutant.id)) job,
      ];
      if (check != null) {
        restoreBackups(package);
        pending.add(check);
      } else if (pending.isEmpty) {
        if (suites.isEmpty) break;
        restoreBackups(package);
        // Initializers and parts need a separate compile. Use the same
        // driver and baseline timings, conservatively selecting every
        // non-calibration owner test when there is no body to instrument.
        if (mode != null) {
          standalone = true;
          final next = jobs.where((job) => job.status == null).firstOrNull;
          if (next == null) break;
          pending.add(next);
          if (!next.broad) run.oneByOne++;
          _backup(package, next.file);
          File(p.join(package, next.file))
              .writeAsStringSync(next.mutant.applyTo(sources[next.file]!));
        }
      } else {
        _install(package, schemata);
      }
      _writeDriver(
        package: package,
        packageName: packageName,
        flutter: flutter,
        files: [
          for (final entry in schemata.entries)
            if (!standalone && entry.value.builtIn.isNotEmpty) entry.key,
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
          'standalone': standalone || check != null,
          if (confirmation != null) 'confirm': jsonDecode(confirmation),
          'baselineOwners': _encodeOwners(baselineOwners),
          'log': ?log,
          'mutants': [
            for (final job in pending)
              {
                'id': job.mutant.id,
                'body': ?bodies[job.mutant.id],
                'spentMs': job.spentMs,
                'broad': job.broad,
                'owners': _encodeOwners(job.owners),
                if (log != null) 'milestone': job.milestone,
              },
          ],
        }),
      );
      if (File(resultsPath).existsSync()) File(resultsPath).deleteSync();

      if (!standalone) run.starts++;
      final timer = standalone ? run.inOneByOne : run.inDriver;
      timer.start();
      final started = await _startDriver(
        testCommand: testCommand,
        driverPath: driverPath,
        package: package,
        environment: environment,
        resultsPath: resultsPath,
      );
      timer.stop();
      final events = _readEvents(resultsPath);
      final byId = {for (final job in pending) job.mutant.id: job};
      void finishSelection(_Job job, String verdict) {
        if (confirmation == null) {
          job.finish(verdict);
        } else {
          for (final copy in jobs.where((j) => j.confirm == confirmation)) {
            copy.finish(verdict);
          }
        }
      }

      int? inFlight;
      Set<String>? counted;
      String? replay;
      String? chunk;
      int? deadline;
      var cut = false;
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
          case {'e': 'confirm', 'id': final int id, 'spentMs': final int spent}:
            inFlight = id;
            deadline = null;
            byId[id]!.spentMs = spent;
          case {'e': 'cut'}:
            cut = true;
          case {'e': 'baseline'}:
            baseline.check(event, rootMode: mode == 'root');
          case {
            'e': 'start',
            'id': final int id,
            'suite': final int suite,
            'tests': final List<Object?> tests,
            'deadline': final int until,
          }:
            inFlight = id;
            deadline = until;
            byId[id]!.testsTotal = event['total']! as int;
            counted = (event['counted'] as List?)?.cast<String>().toSet();
            chunk = jsonEncode({'suite': suite, 'tests': tests});
            replay = _replay(
              flutter,
              testCommand.first,
              suites[suite],
              tests.first! as String,
            );
          case {
            'e': 'test',
            'suite': final int suite,
            'name': final String name,
          }:
            if (inFlight != null) byId[inFlight]!.testsStarted++;
            replay = _replay(flutter, testCommand.first, suites[suite], name);
          case {
            'e': 'completed',
            'suite': final int suite,
            'name': final String name,
          }:
            if (inFlight != null &&
                (counted == null || counted.contains(name))) {
              byId[inFlight]!.completed.add((suite, name));
            }
          case {
            'e': 'done',
            'id': final int id,
            'status': final String s,
            'spentMs': final int spent,
          }:
            final job = byId[id]!;
            job.spentMs = spent;
            if (s == 'Confirm') {
              job.confirm = chunk;
            } else {
              finishSelection(job, s);
              if (s == timeout) job.replay = replay;
            }
            inFlight = null;
        }
      }
      if (mode != null) run.mode = mode;
      if (events.any((event) => event['e'] == 'end')) {
        if (pending.isEmpty && mode == null) break;
        continue;
      }
      if (inFlight != null && deadline == null) {
        // The clean subset itself terminated the runner. Retry the owner
        // tests without charging the confirmation to the mutant's budget.
        finishSelection(byId[inFlight]!, 'Broaden');
        continue;
      }
      if (inFlight != null && !cut && !started.stalled) {
        // A mutant called exit() or terminated the runner. Require the
        // exact interrupted chunk to pass on clean code before crediting it.
        final job = byId[inFlight]!;
        job.spentMs =
            (10000 - (deadline! - DateTime.now().millisecondsSinceEpoch)).clamp(
              0,
              10000,
            );
        job.confirm = chunk;
        continue;
      }
      if (inFlight != null) {
        final job = byId[inFlight]!
          ..status = timeout
          ..replay = replay;
        if (log != null) {
          File(log).writeAsStringSync(
            "${job.milestone.replaceFirst('gap survived', 'gap timeout')}\n",
            mode: FileMode.append,
          );
        }
        err.writeln(
          'sibyl_gaps: mutant $inFlight stalled; starting again with the rest',
        );
        continue;
      }
      if (standalone) {
        final job = pending.single;
        if (confirmation == null &&
            compileErrorLine.allMatches(started.output).any((match) {
              final path = match.group(1)!.replaceAll(r'\', '/');
              return path == job.file || path.endsWith('/${job.file}');
            })) {
          job.status = compileError;
          run.compileErrors++;
          continue;
        }
        throw InternalError(
          'the standalone driver ended without a result: ${_tail(started.output)}',
        );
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
    run.builtIn = jobs.length - run.oneByOne;
  } finally {
    restoreBackups(package);
    if (driverDir.existsSync()) driverDir.deleteSync(recursive: true);
    for (final path in [jobsPath, resultsPath, '$jobsPath.profile']) {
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
        replay: job.replay,
        testsStarted: job.status == timeout ? job.testsStarted : null,
        testsCompleted: job.status == timeout ? job.completed.length : null,
        testsTotal: job.status == timeout ? job.testsTotal : null,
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

/// The driver enforces copy budgets. Keep a separate backstop for a
/// runner that stalls during startup, a baseline or shutdown.
Future<_Started> _startDriver({
  required List<String> testCommand,
  required String driverPath,
  required String package,
  required Map<String, String> environment,
  required String resultsPath,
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
    }
    if (DateTime.now().difference(lastChange) > const Duration(minutes: 6)) {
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

String _replay(bool flutter, String executable, String suite, String name) {
  String quote(String text) => Platform.isWindows
      ? "'${text.replaceAll("'", "''")}'"
      : "'${text.replaceAll("'", r"'\''")}'";
  final args =
      'run sibyl:replay ${flutter ? 'flutter' : 'dart'} '
      '${quote(suite)} ${quote(name)}${name.endsWith(' generated') ? ' $gapsSeed' : ''}';
  if (!flutter) return 'dart $args';
  final root = p.dirname(p.dirname(p.absolute(executable)));
  final dart = quote(
    p.join(
      root,
      'bin',
      'cache',
      'dart-sdk',
      'bin',
      Platform.isWindows ? 'dart.exe' : 'dart',
    ),
  );
  if (!Platform.isWindows) return 'FLUTTER_ROOT=${quote(root)} $dart $args';
  return '& { \$old = \$env:FLUTTER_ROOT; try { \$env:FLUTTER_ROOT = ${quote(root)}; '
      '& $dart $args } finally { \$env:FLUTTER_ROOT = \$old } }';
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
                  if (mutant.status == timeout) ...{
                    'statusReason': 'out of time',
                    'testsStarted': mutant.testsStarted,
                    'testsCompleted': mutant.testsCompleted,
                    'testsTotal': mutant.testsTotal,
                  },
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
