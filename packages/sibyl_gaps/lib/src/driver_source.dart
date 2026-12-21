import 'dart:convert';

/// One test file whose oracles judge mutants, as the driver imports it.
final class const DriverSuite({
  /// The import URI of the test file, relative to the driver.
  required final String import,

  /// The import URI of the `flutter_test_config.dart` that `flutter test`
  /// would wrap the test file in, relative to the driver, or `null`.
  final String? config,
});

/// The source of the test file that judges every mutant of a run in one
/// start of the test runner.
///
/// It reads its jobs from [jobsPath] (written by the engine before each
/// start, so a restart needs no new compile), declares the oracles of each
/// suite afresh for each mutant, runs only the tests of the mutant's owner
/// laws with fail-fast, and appends one JSON line per event to
/// [resultsPath]:
///
/// - `{"e":"mode","mode":"isolate"|"root","why":...}`: where mutants run. A
///   fresh isolate per mutant when the baseline passes there; otherwise the
///   root isolate, with the baseline run again after every kill.
/// - `{"e":"baseline","ok":bool,"by":...,"error":...,"ms":...,"outcomes":[...]}`:
///   a run of the owner tests on unchanged code; `outcomes` is
///   `<test name> success|skipped` of every test it ran, sorted. Two run
///   before the first mutant.
/// - `{"e":"start","id":n}` and `{"e":"done","id":n,"status":...,"by":...,"ms":...}`
/// - `{"e":"end"}`
String driverSource({
  required bool flutter,
  required List<String> targets,
  required List<DriverSuite> suites,
  required String jobsPath,
  required String resultsPath,
  required int baselineEvery,
}) {
  final imports = StringBuffer();
  for (final (index, target) in targets.indexed) {
    imports.writeln("import '$target' as t$index;");
  }
  for (final (index, suite) in suites.indexed) {
    imports.writeln("import '${suite.import}' as s$index;");
    if (suite.config != null) {
      imports.writeln("import '${suite.config}' as c$index;");
    }
  }
  final setters = [
    for (var index = 0; index < targets.length; index++)
      '  t$index.sibylGapsMutant = id;',
  ].join('\n');
  final declares = [
    for (final (index, suite) in suites.indexed)
      if (suite.config == null)
        '    case $index: declarer.declare(s$index.main);'
      else
        '    case $index:\n      await c$index.testExecutable(() => declarer.declare(s$index.main));',
  ].join('\n');
  final runner = flutter
      ? "import 'package:flutter_test/flutter_test.dart' as runner;"
      : "import 'package:test/test.dart' as runner;";
  return _template
      .replaceAll('/*RUNNER*/', runner)
      .replaceAll('/*IMPORTS*/', imports.toString().trimRight())
      .replaceAll('/*SETTERS*/', setters)
      .replaceAll('/*DECLARES*/', declares)
      .replaceAll('/*JOBS*/', jsonEncode(jobsPath))
      .replaceAll('/*RESULTS*/', jsonEncode(resultsPath))
      .replaceAll('/*EVERY*/', '$baselineEvery');
}

const _template = r'''
// Written by sibyl_gaps for one run and deleted after it.
// ignore_for_file: type=lint, implementation_imports, depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:test_api/backend.dart';
import 'package:test_api/src/backend/suite.dart';
/*RUNNER*/

/*IMPORTS*/

const _jobsPath = /*JOBS*/;
const _resultsPath = /*RESULTS*/;
const _baselineEvery = /*EVERY*/;

void _setMutant(int id) {
/*SETTERS*/
}

Future<void> _declare(int suite, Declarer declarer) async {
  switch (suite) {
/*DECLARES*/
  }
}

void _emit(Map<String, Object?> event) {
  File(_resultsPath).writeAsStringSync(
    '${jsonEncode(event)}\n',
    mode: FileMode.append,
    flush: true,
  );
}

bool _owned(String name, List<String> owners) => owners.any(
  (id) => name == id || name.startsWith('$id ') || name.contains(' $id '),
);

String _oneLine(Object error) {
  final text = '$error'.replaceAll('\n', ' ');
  return text.length > 4000 ? '${text.substring(0, 4000)}…' : text;
}

typedef Owners = List<(int, List<String>)>;

Owners _owners(List entries) => [
  for (final entry in entries)
    (entry['suite'] as int, (entry['ids'] as List).cast<String>()),
];

/// Runs the owner tests of [owners] with mutant [id] at work.
/// Stops at the first test that fails. A test with `skip:` is not run.
Future<Map<String, Object?>> _judge(
  int id,
  Owners owners,
) async {
  final watch = Stopwatch()..start();
  _setMutant(id);
  String? by;
  String? error;
  final outcomes = <String>[];
  final done = Completer<bool>();
  runZonedGuarded(
    () async {
      for (final (index, ids) in owners) {
        final declarer = Declarer();
        await _declare(index, declarer);
        final group = declarer.build().filter((test) => _owned(test.name, ids));
        if (group == null) continue;
        final suite = Suite(group, SuitePlatform(Runtime.vm));

        Future<bool> runTest(
          Test test,
          List<Group> parents, {
          bool hidden = false,
        }) async {
          if (test.metadata.skip) {
            if (!hidden) outcomes.add('${test.name} skipped');
            return true;
          }
          final live = test.load(suite, groups: parents);
          await live.run();
          if (live.state.result.isPassing) {
            if (!hidden) outcomes.add('${test.name} success');
            return true;
          }
          by ??= test.name;
          error ??= live.errors.isEmpty ? null : _oneLine(live.errors.first.error);
          return false;
        }

        Future<bool> runGroup(Group group, List<Group> parents) async {
          final chain = [...parents, group];
          final setUpAll = group.setUpAll;
          if (setUpAll != null &&
              !await runTest(setUpAll, chain, hidden: true)) {
            return false;
          }
          for (final entry in group.entries) {
            final ok = entry is Group
                ? await runGroup(entry, chain)
                : await runTest(entry as Test, chain);
            if (!ok) return false;
          }
          final tearDownAll = group.tearDownAll;
          if (tearDownAll != null &&
              !await runTest(tearDownAll, chain, hidden: true)) {
            return false;
          }
          return true;
        }

        if (!await runGroup(group, const [])) {
          if (!done.isCompleted) done.complete(false);
          return;
        }
      }
      if (!done.isCompleted) done.complete(true);
    },
    (e, stack) {
      by ??= 'an uncaught ${e.runtimeType}';
      error ??= _oneLine(e);
      if (!done.isCompleted) done.complete(false);
    },
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) {}),
  );
  final ok = await done.future;
  _setMutant(-1);
  return {
    'status': ok ? 'Survived' : 'Killed',
    'by': by,
    'error': error,
    'ms': watch.elapsedMilliseconds,
    if (id == -1) 'outcomes': outcomes..sort(),
  };
}

Future<void> _isolateMain(List<Object?> args) async {
  final port = args[0] as SendPort;
  final result = await _judge(
    args[1] as int,
    args[2] as Owners,
  );
  Isolate.exit(port, result);
}

Future<Map<String, Object?>> _inIsolate(
  int id,
  Owners owners,
  Duration limit,
) async {
  final port = ReceivePort();
  final isolate = await Isolate.spawn(
    _isolateMain,
    [port.sendPort, id, owners],
    onExit: port.sendPort,
    debugName: 'sibyl_gaps mutant',
  );
  final timer = Timer(limit, () {
    isolate.kill(priority: Isolate.immediate);
    port.sendPort.send('timeout');
  });
  final message = await port.first;
  timer.cancel();
  port.close();
  return switch (message) {
    final Map<Object?, Object?> result => result.cast<String, Object?>(),
    'timeout' => {'status': 'Timeout', 'by': 'over ${limit.inMilliseconds} ms'},
    _ => {'status': 'Killed', 'by': 'the isolate ended without a verdict'},
  };
}

void main() {
  runner.test('sibyl_gaps', () async {
    final jobs = jsonDecode(File(_jobsPath).readAsStringSync()) as Map;
    final baselineOwners = _owners(jobs['baselineOwners'] as List);
    final log = jobs['log'] as String?;
    final mutants = [
      for (final job in jobs['mutants'] as List)
        (
          job['id'] as int,
          _owners(job['owners'] as List),
          job['milestone'] as String?,
        ),
    ];
    var isolated = jobs['mode'] != 'root';
    var limit = Duration(milliseconds: jobs['limitMs'] as int? ?? 0);

    Future<Map<String, Object?>> run(int id, Owners owners) =>
        isolated
            ? _inIsolate(id, owners, limit)
            : _judge(id, owners);

    Future<bool> baseline() async {
      final result = await run(-1, baselineOwners);
      final ok = result['status'] == 'Survived';
      _emit({'e': 'baseline', 'ok': ok, ...result});
      return ok;
    }

    if (jobs['mode'] == null) {
      // The first start: the baseline in the root isolate, then in a fresh
      // one, decides where mutants run.
      isolated = false;
      // The second run is the one in a fresh isolate when it passes there,
      // else another in the root isolate.
      final root = await _judge(-1, baselineOwners);
      _emit({'e': 'baseline', 'ok': root['status'] == 'Survived', ...root});
      if (root['status'] != 'Survived') return;
      if (jobs['noMutants'] == true) {
        _emit({'e': 'end'});
        return;
      }
      final iso = await _inIsolate(
        -1,
        baselineOwners,
        const Duration(minutes: 5),
      );
      isolated = iso['status'] == 'Survived';
      _emit({
        'e': 'mode',
        'mode': isolated ? 'isolate' : 'root',
        'why': isolated ? null : '${iso['by']}: ${iso['error']}',
      });
      final slowest = [root['ms'] as int, iso['ms'] as int? ?? 0]
          .reduce((a, b) => a > b ? a : b);
      limit = Duration(milliseconds: 5000 + slowest * 20);
      _emit({'e': 'limit', 'ms': limit.inMilliseconds});
      if (isolated) {
        _emit({'e': 'baseline', 'ok': true, ...iso});
      } else if (!await baseline()) {
        return;
      }
    }

    var sinceBaseline = 0;
    for (final (id, owners, milestone) in mutants) {
      _emit({'e': 'start', 'id': id});
      final result = await run(id, owners);
      _emit({'e': 'done', 'id': id, ...result});
      if (log != null && result['status'] == 'Survived') {
        File(log).writeAsStringSync('$milestone\n', mode: FileMode.append);
      }
      sinceBaseline++;
      final leaky = !isolated && result['status'] != 'Survived';
      if (leaky || sinceBaseline >= _baselineEvery) {
        sinceBaseline = 0;
        if (!await baseline()) return;
      }
    }
    if (!await baseline()) return;
    _emit({'e': 'end'});
  }, timeout: runner.Timeout.none);
}
''';
