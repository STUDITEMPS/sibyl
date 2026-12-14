import 'dart:io';

import 'package:sibyl/runner.dart';
import 'package:sibyl/sibyl.dart';
import 'package:test/test.dart';

import 'support/fixture_runner.dart';

const law = Law(
  statement: 'The echo equals the input.',
  authority: 'test',
  limits: 'none',
);

/// An oracle over int histories; the parts default to a correct echo.
Oracle<int, int> echoOracle({
  int Function(int history)? model,
  void Function(int history, Observe observe)? driver,
  Verdict Function(int history, List<Observation> observations, int expected)?
  check,
}) => Oracle<int, int>(
  id: 'echo',
  law: law,
  model: model ?? (h) => h,
  driver: driver ?? (h, observe) => observe('echo', h),
  check:
      check ??
      (h, observations, expected) =>
          differs(
            'echo',
            actual: [for (final o in observations) (o.checkpoint, o.value)],
            expected: [('echo', expected)],
          ) ??
          pass,
  suitePath: callerSuitePath(StackTrace.current),
);

void main() {
  group('judge', () {
    test('runs model, driver and check, and returns the verdict', () async {
      final judgement = await judge(echoOracle(), 3);
      expect(judgement.verdict, isA<Pass>());
      expect(judgement.observations.single.checkpoint, 'echo');
      expect(judgement.observations.single.value, 3);
    });

    test('records a driver throw as a throws observation', () async {
      List<Observation>? seen;
      final judgement = await judge(
        echoOracle(
          driver: (h, observe) {
            observe('before', h);
            throw StateError('full');
          },
          check: (h, observations, expected) {
            seen = observations;
            return pass;
          },
        ),
        1,
      );
      expect(judgement.verdict, isA<Pass>(), reason: 'the check still runs');
      expect(
        [for (final o in seen!) (o.checkpoint, o.value)],
        [('before', 1), ('throws', 'StateError: Bad state: full')],
      );
    });

    test('records an async driver throw as a throws observation', () async {
      final judgement = await judge(
        Oracle<int, int>(
          id: 'async',
          law: law,
          model: (h) => h,
          driver: (h, observe) async {
            await Future<void>.delayed(Duration.zero);
            throw ArgumentError('bad');
          },
          check: (_, _, _) => pass,
        ),
        1,
      );
      expect(judgement.observations.single.checkpoint, 'throws');
      expect(
        judgement.observations.single.value,
        'ArgumentError: Invalid argument(s): bad',
      );
    });

    test('raises an OracleError when the model throws', () async {
      final driverRan = <int>[];
      await expectLater(
        judge(
          echoOracle(
            model: (h) => throw StateError('model bug'),
            driver: (h, observe) => driverRan.add(h),
          ),
          5,
        ),
        throwsA(
          isA<OracleError>()
              .having((e) => e.part, 'part', 'model')
              .having((e) => e.lawId, 'lawId', 'echo')
              .having((e) => e.history, 'history', 5)
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  contains("the model of law 'echo' threw"),
                  contains('model bug'),
                  contains('bug in the oracle, not a law violation'),
                  contains('history: 5'),
                ),
              ),
        ),
      );
      expect(driverRan, isEmpty, reason: 'the model runs first');
    });

    test('raises an OracleError when the check throws', () async {
      await expectLater(
        judge(echoOracle(check: (_, _, _) => throw StateError('oops')), 1),
        throwsA(isA<OracleError>().having((e) => e.part, 'part', 'check')),
      );
    });
  });

  group('checkHistory', () {
    test('ignores a driver observation after its history was judged', () async {
      late Observe lateObserve;
      final oracle = echoOracle(
        driver: (history, observe) {
          observe('echo', history);
          lateObserve = observe;
        },
      );
      final result = await judge(oracle, 4);
      lateObserve('late', 0);
      expect(result.observations.map((observation) => observation.checkpoint), [
        'echo',
      ]);
    });

    test('passes silently when the law holds', () async {
      await checkHistory(echoOracle(), 1);
    });

    test('throws an OracleViolation that carries everything', () async {
      final oracle = echoOracle(driver: (h, observe) => observe('echo', h + 1));
      Object? thrown;
      try {
        await checkHistory(oracle, 4);
      } on OracleViolation catch (e) {
        thrown = e;
      }
      final message = thrown.toString();
      expect(message, contains("law 'echo' violated at checkpoint 'echo'"));
      expect(message, contains('law: The echo equals the input.'));
      expect(message, contains(r'difference: at [0].$2: expected 4, actual 5'));
      expect(message, contains("actual: [('echo', 5)]"));
      expect(message, contains("expected: [('echo', 4)]"));
      expect(message, contains('history: 4'));
      expect(
        message,
        contains(
          'replay: dart run sibyl:replay dart test/oracle_property_test.dart '
          "'checkHistory throws an OracleViolation that carries everything'",
        ),
      );
    });
  });

  group('replayLine', () {
    test('adds the seed and the runner, and quotes the name', () {
      final oracle = Oracle<int, int>(
        id: 'x',
        law: law,
        model: (h) => h,
        driver: (_, _) {},
        check: (_, _, _) => pass,
        suitePath: 'test/a b.dart',
        runner: 'flutter',
      );
      expect(
        replayLine(oracle, seed: 42),
        "dart run sibyl:replay flutter 'test/a b.dart' "
        "'replayLine adds the seed and the runner, and quotes the name' 42",
      );
    });

    test("escapes a ' in the test name", () {
      expect(
        replayLine(echoOracle()),
        contains(
          Platform.isWindows
              ? "'replayLine escapes a '' in"
              : r"'replayLine escapes a '\'' in",
        ),
      );
    });
  });

  group('callerSuitePath', () {
    test('takes the first file frame, after package frames', () {
      final trace = StackTrace.fromString(
        '#0      oracleProperty (package:sibyl/src/oracle_property.dart:40:20)\n'
        '#1      main (file:///elsewhere/proj/test/x_test.dart:10:3)\n'
        '#2      later (file:///elsewhere/other.dart:1:1)\n',
      );
      expect(callerSuitePath(trace), '/elsewhere/proj/test/x_test.dart');
    });

    test('is relative to the package for the calling test file', () {
      expect(
        callerSuitePath(StackTrace.current),
        'test/oracle_property_test.dart',
      );
    });

    test('is null without a file frame', () {
      expect(callerSuitePath(StackTrace.fromString('#0 f (dart:core)')), null);
    });
  });

  group('checkDeterminism', () {
    test('passes for a deterministic driver', () async {
      await checkDeterminism(echoOracle(), [1, 2, 3]);
    });

    test('fails when a history observes differently twice', () async {
      var calls = 0;
      final oracle = echoOracle(
        driver: (h, observe) => observe('calls', calls++),
      );
      await expectLater(
        checkDeterminism(oracle, [7]),
        throwsA(
          isA<TestFailure>().having(
            (e) => e.message,
            'message',
            allOf(
              contains("determinism: law 'echo' observed history 7"),
              contains(r'at [0].$2: expected 0, actual 1'),
            ),
          ),
        ),
      );
    });
  });

  group('stack_oracle fixture', () {
    late Map<String, FixtureTest> tests;
    const planted = 'stack.capacity example: push 1, push 2, push 3, push 4';

    setUpAll(() async {
      tests = await runFixture('test/fixtures/stack_oracle.dart');
    });

    test('the in-capacity example passes', () {
      expect(
        tests['stack.capacity example: push 1, push 2, pop']!.result,
        'success',
      );
    });

    test('the planted-bug example fails with a full violation', () {
      final test = tests[planted]!;
      expect(test.result, 'error');
      final message = test.errors.single;
      expect(message, contains('OracleViolation'));
      expect(message, contains("law 'stack.capacity'"));
      expect(message, contains('A push at capacity throws StateError'));
      expect(message, contains("checkpoint 'throws'"));
      expect(message, contains("actual: ('push', [2, 3, 4])"));
      expect(
        message,
        contains("expected: ('throws', 'StateError: Bad state: full')"),
      );
      expect(
        message,
        contains("history: ['push 1', 'push 2', 'push 3', 'push 4']"),
      );
      expect(
        message,
        contains(
          "replay: dart run sibyl:replay dart test/fixtures/stack_oracle.dart '$planted'",
        ),
      );
    });

    test('the determinism unit passes for the deterministic driver', () {
      expect(tests['stack.capacity determinism']!.result, 'success');
    });

    test('the replay line reruns only the planted-bug example', () async {
      final replayed = await runReplay(
        'test/fixtures/stack_oracle.dart',
        planted,
      );
      expect(replayed.exitCode, 1);
      expect(replayed.stderr, contains('OracleViolation'));
      final miss = await runReplay(
        'test/fixtures/stack_oracle.dart',
        planted.substring(0, planted.length - 1),
      );
      expect(miss.exitCode, 79);
      expect(miss.stderr, contains('never ran'));
    });
  });

  test('a throwing model fails its example and its calibration', () async {
    final tests = await runFixture('test/fixtures/broken_model_oracle.dart');
    for (final name in [
      'broken.model example: 1',
      'broken.model calibration: over the broken model',
    ]) {
      final test = tests[name]!;
      expect(test.result, 'error', reason: name);
      expect(
        test.errors.single,
        allOf(
          contains(
            "OracleError: the model of law 'broken.model' threw: "
            'Bad state: model bug',
          ),
          contains('This is a bug in the oracle, not a law violation.'),
        ),
        reason: name,
      );
    }
  });

  test('a nondeterministic example fails the determinism unit', () async {
    final tests = await runFixture(
      'test/fixtures/nondeterministic_oracle.dart',
    );
    expect(tests['counter.stable example: 1']!.result, 'success');
    final determinism = tests['counter.stable determinism']!;
    expect(determinism.result, 'failure');
    expect(
      determinism.errors.single,
      contains("determinism: law 'counter.stable' observed history 1"),
    );
  });
}
