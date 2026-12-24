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
///   fresh isolate per chunk when the baseline passes there; otherwise the
///   root isolate, with the baseline run again after every kill.
/// - `{"e":"baseline","ok":bool,"by":...,"error":...,"ms":...,"outcomes":[...]}`:
///   a run of the owner tests on unchanged code; `outcomes` is
///   `<test name> success|skipped` of every test it ran, sorted. Two run
///   before the first mutant.
/// - `start` and `test` identify the pending test for a timeout replay.
///   `completed` records progress even in a batch cut short by the limit.
/// - `confirm` runs the same chunk on unchanged code. Root and standalone
///   copies return `Confirm` to request a fresh test process for that check.
/// - `{"e":"done","id":n,"status":...}`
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
      '  t$index.sibylGapsMutant = id; t$index.sibylGapsReached = reached;',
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

void _setMutant(int id, [Set<int>? reached]) {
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
    flush: event['e'] != 'test' && event['e'] != 'completed',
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

// Coarse timing keeps fast tests in file order despite clock noise.
int _step(int ms) {
  if (ms < 100) return 0;
  var step = 100;
  while (step * 2 <= ms) step *= 2;
  return step;
}

// Each chunk runs in declaration order, with the group's normal hooks.
// The next chunk costs at least a second or the preceding chunks combined.
Iterable<(int, List<String>)> _chunks(Map profile, Owners owners, int? body, int id, bool broad) sync* {
  for (final (suite, ids) in owners) {
    final tests = (profile[suite.toString()] as List).cast<Map>();
    if (broad) {
      final all = [
        for (final test in tests)
          if (test['kind'] != 'calibration' && _owned(test['name'], ids))
            test['name'] as String,
      ];
      if (all.isNotEmpty) yield (suite, all);
      continue;
    }
    var before = 0;
    // A batch runs in file order. Separate batches keep the tests whose
    // observed condition would change ahead of the other reaching tests.
    for (final (kind, preferred) in [
      for (final kind in ['example', 'generated', 'determinism'])
        ...[(kind, true), (kind, false)],
    ]) {
      final order = [
        for (final (i, test) in tests.indexed)
          if (test['kind'] == kind && _owned(test['name'], ids) &&
              (body == null || test['hits'].contains(body)) &&
              test['hits'].contains(~id) == preferred) i,
      ]..sort((a, b) {
        final time = (tests[a]['step'] as int).compareTo(tests[b]['step']);
        return time != 0 ? time : a.compareTo(b);
      });
      var chunk = <int>[];
      var time = 0;
      for (final i in order) {
        chunk.add(i);
        time += tests[i]['step'] as int;
        if (time >= 1000 && time >= before || i == order.last) {
          yield (suite, [for (final j in chunk..sort()) tests[j]['name'] as String]);
          before += time;
          time = 0;
          chunk = [];
        }
      }
    }
  }
}

/// Runs the owner tests of [owners] with mutant [id] at work.
/// Stops at the first test that fails. A test with `skip:` is not run.
Future<Map<String, Object?>> _judge(
  int id,
  Owners owners, [
  List<String>? selection,
]) async {
  final watch = Stopwatch()..start();
  final profile = <String, List<Map<String, Object>>>{};
  final reached = <int>{};
  _setMutant(id, selection == null ? reached : null);
  String? by;
  String? error;
  final outcomes = <String>[];
  final done = Completer<bool>();
  runZonedGuarded(
    () async {
      for (final (index, ids) in owners) {
        reached.clear();
        final shared = <int>{};
        final samples = profile['$index'] = [];
        final declarer = Declarer();
        await _declare(index, declarer);
        final group = declarer.build().filter((test) =>
            selection?.contains(test.name) ?? _owned(test.name, ids));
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
          if (selection == null) {
            shared.addAll(reached);
            reached.clear();
          } else if (id >= 0 && !hidden) {
            _emit({'e': 'test', 'suite': index, 'name': test.name});
          }
          final timer = Stopwatch()..start();
          final live = test.load(suite, groups: parents);
          await live.run();
          if (!hidden && id >= 0) {
            _emit({'e': 'completed', 'suite': index, 'name': test.name});
          }
          if (!hidden && selection == null) {
            final parent = parents.last.name;
            final label = test.name.startsWith('$parent ')
                ? test.name.substring(parent.length + 1) : test.name;
            samples.add({
              'name': test.name,
              'kind': label.startsWith('calibration: ') ? 'calibration'
                  : label == 'generated' || label == 'determinism' ? label : 'example',
              'step': _step(timer.elapsedMilliseconds),
              'hits': reached.toList(),
            });
            reached.clear();
          }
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
            if (!ok || done.isCompleted) return false;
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
        // Reaching a function while declaring the suite or in a shared
        // hook makes any of its tests a potential judge.
        shared.addAll(reached);
        for (final sample in samples) {
          // Shared hooks imply reach, but give no test-specific priority.
          (sample['hits'] as List<int>).addAll(shared.where((hit) => hit >= 0));
        }
      }
      if (!done.isCompleted) done.complete(true);
    },
    (e, stack) {
      by ??= 'an uncaught ${e.runtimeType}';
      error ??= _oneLine(e);
      if (!done.isCompleted) done.complete(false);
    },
    zoneValues: {#sibylGapsMutant: id >= 0},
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
    if (selection == null) 'profile': profile,
  };
}

Future<void> _isolateMain(List<Object?> args) async {
  final port = args[0] as SendPort;
  final result = await _judge(
    args[1] as int,
    args[2] as Owners,
    args[3] as List<String>?,
  );
  Isolate.exit(port, result);
}

Future<Map<String, Object?>> _inIsolate(
  int id,
  Owners owners,
  Duration limit, [
  List<String>? selection,
]) async {
  final port = ReceivePort();
  final isolate = await Isolate.spawn(
    _isolateMain,
    [port.sendPort, id, owners, selection],
    onExit: port.sendPort,
    debugName: 'sibyl_gaps mutant',
  );
  final timer = Timer(limit, () {
    port.sendPort.send('timeout');
    isolate.kill(priority: Isolate.immediate);
  });
  final message = await port.first;
  timer.cancel();
  port.close();
  return switch (message) {
    final Map<Object?, Object?> result => result.cast<String, Object?>(),
    'timeout' => {'status': 'Timeout', 'by': 'over ${limit.inMilliseconds} ms'},
    _ => {'status': 'Error', 'by': 'the isolate ended without a verdict'},
  };
}

// A synchronous loop blocks the root isolate's own timers. Stop this
// worker (flutter_tester for widgets), leaving its launcher to reap it.
void _watchRoot(DateTime deadline) {
  Timer(deadline.difference(DateTime.now()), () {
    _emit({'e': 'cut'});
    Process.killPid(pid, ProcessSignal.sigkill);
  });
}

void main() {
  runner.test('sibyl_gaps', () async {
    final jobs = jsonDecode(File(_jobsPath).readAsStringSync()) as Map;
    final baselineOwners = _owners(jobs['baselineOwners'] as List);
    final log = jobs['log'] as String?;
    final standalone = jobs['standalone'] == true;
    var isolated = jobs['mode'] != 'root';
    const baselineLimit = Duration(minutes: 5);
    final profileFile = File('$_jobsPath.profile');
    Future<Map<String, Object?>> run(
      int id, Owners owners, Duration limit, [List<String>? tests]
    ) => isolated ? _inIsolate(id, owners, limit, tests) : _judge(id, owners, tests);

    Map? first;
    bool record(Map<String, Object?> result, {bool save = false}) {
      final ok = result['status'] == 'Survived';
      final profile = result.remove('profile') as Map?;
      if (ok && save) {
        // Either clean run may supply reach or effect evidence. Match by
        // suite and name since the two declarations can differ in order.
        for (final suite in profile!.keys) {
          final earlier = {
            for (final test in first![suite] as List) test['name']: test['hits'],
          };
          for (final test in profile[suite] as List) {
            final hits = earlier[test['name']] as List? ?? [];
            test['hits'] = {...hits, ...test['hits'] as List}.toList();
          }
        }
        profileFile.writeAsStringSync(jsonEncode(profile));
        first = null;
      }
      _emit({'e': 'baseline', 'ok': ok, ...result});
      return ok;
    }

    Future<bool> baseline({bool save = false}) async =>
        record(await run(-1, baselineOwners, baselineLimit), save: save);

    if (jobs['mode'] == null) {
      // The first start: the baseline in the root isolate, then in a fresh
      // one, decides where mutants run.
      isolated = false;
      // The second run is the one in a fresh isolate when it passes there,
      // else another in the root isolate.
      final initial = await run(-1, baselineOwners, baselineLimit);
      first = initial['profile'] as Map?;
      if (!record(initial)) return;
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
      if (isolated) {
        record(iso, save: true);
      } else if (!await baseline(save: true)) {
        return;
      }
    }

    final profile = jsonDecode(profileFile.readAsStringSync()) as Map;
    var sinceBaseline = 0;
    for (final job in jobs['mutants'] as List) {
      final id = job['id'] as int;
      final owners = _owners(job['owners'] as List);
      final milestone = job['milestone'] as String?;
      final confirmation = jobs['confirm'] as Map?;
      final body = job['body'] as int?;
      final reaching = _chunks(profile, owners, body, id, false).toList();
      final keys = {
        for (final (suite, tests) in reaching)
          for (final name in tests) (suite, name),
      };
      final broad = job['broad'] == true;
      final chunks = confirmation != null
          ? [(confirmation['suite'] as int, (confirmation['tests'] as List).cast<String>())]
          : broad ? _chunks(profile, owners, body, id, true) : reaching;
      final watch = Stopwatch();
      final spent = job['spentMs'] as int;
      final budget = Duration(milliseconds: 10000 - spent);
      var status = 'Survived';
      for (final (suite, tests) in chunks) {
        final subset = owners.where((owner) => owner.$1 == suite).toList();
        Future<bool> clean() async {
          _emit({'e': 'confirm', 'id': id, 'spentMs': spent + watch.elapsedMilliseconds});
          final result = await run(-1, subset, baselineLimit, tests);
          final expected = [for (final name in tests) '$name success']..sort();
          return result['status'] == 'Survived' &&
              jsonEncode(result['outcomes']) == jsonEncode(expected);
        }
        if (confirmation != null) {
          status = await clean() ? 'Killed' : 'Broaden';
          break;
        }
        final remaining = budget - watch.elapsed;
        final deadline = DateTime.now().add(remaining);
        _emit({'e': 'start', 'id': id, 'suite': suite, 'tests': tests,
          'total': keys.length,
          if (broad) 'counted': tests.where((name) => keys.contains((suite, name))).toList(),
          'deadline': deadline.millisecondsSinceEpoch});
        if (remaining <= Duration.zero) {
          status = 'Timeout';
          break;
        }
        final watchdog = isolated ? null : await Isolate.spawn(_watchRoot, deadline);
        watch.start();
        final result = await run(id, subset, remaining, tests);
        watch.stop();
        watchdog?.kill(priority: Isolate.immediate);
        status = watch.elapsed >= budget ? 'Timeout' : result['status'] as String;
        if (status == 'Killed' || status == 'Error') {
          if (standalone || !isolated) {
            status = 'Confirm';
          } else if (await clean()) {
            status = 'Killed';
          } else {
            status = 'Broaden';
          }
        }
        if (status != 'Survived') break;
      }
      _emit({'e': 'done', 'id': id, 'status': status,
        'spentMs': spent + watch.elapsedMilliseconds});
      if (confirmation == null && log != null &&
          (status == 'Survived' || status == 'Timeout')) {
        final line = status == 'Timeout'
            ? milestone!.replaceFirst('gap survived', 'gap timeout') : milestone;
        File(log).writeAsStringSync('$line\n', mode: FileMode.append);
      }
      if (standalone) continue;
      sinceBaseline++;
      final leaky = !isolated && status != 'Survived';
      if (leaky || sinceBaseline >= _baselineEvery) {
        sinceBaseline = 0;
        if (!await baseline()) return;
      }
    }
    if (!standalone && !await baseline()) return;
    _emit({'e': 'end'});
  }, timeout: runner.Timeout.none);
}
''';
