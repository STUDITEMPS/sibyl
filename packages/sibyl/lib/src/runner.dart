import 'dart:async';
import 'dart:io';

import 'package:sibyl/src/calibration.dart';
import 'package:sibyl/src/errors.dart';
import 'package:sibyl/src/law.dart';
import 'package:sibyl/src/show.dart';
import 'package:sibyl/src/verdict.dart';
import 'package:test/test.dart';
import 'package:test_api/hooks.dart';

/// The parts of one oracle property, shared by every way of running it.
final class const Oracle<H, E>({
  required final String id,
  required final Law law,
  required final E Function(H history) model,
  required final FutureOr<void> Function(H history, Observe observe) driver,
  required final Verdict Function(
    H history,
    List<Observation> observations,
    E expected,
  )
  check,

  /// The test file that declared the property, relative to the package root
  /// when possible. Used for the replay line.
  final String? suitePath,

  /// The test runner named in the replay line: `dart` or `flutter`. A
  /// `dart` oracle run by `flutter test` is replayed with `flutter`.
  final String runner = 'dart',
});

/// What judging one history produced.
final class const Judgement(
  final List<Observation> observations,
  final Verdict verdict,
);

/// Runs [driver] on [history] and returns what it observed.
///
/// A driver throw is recorded as a final `throws` observation with the value
/// `'<Type>: <error>'`; it is production behaviour, not a test failure.
/// Observations made after the driver completes are ignored.
Future<List<Observation>> observeHistory<H>(
  H history,
  FutureOr<void> Function(H history, Observe observe) driver,
) async {
  final observations = <Observation>[];
  var recording = true;
  try {
    await driver(history, (checkpoint, value) {
      if (recording) observations.add(Observation(checkpoint, value));
    });
  } on Object catch (error) {
    observations.add(Observation('throws', '${error.runtimeType}: $error'));
  } finally {
    recording = false;
  }
  return observations;
}

/// Judges one history: `model`, then `driver`, then `check`.
///
/// [driver] and [corrupt] replace or rewrite the production run; calibrations
/// use them. A throwing model or check raises an [OracleError]. [seed] only
/// feeds the replay line.
Future<Judgement> judge<H, E>(
  Oracle<H, E> oracle,
  H history, {
  int? seed,
  FutureOr<void> Function(H history, Observe observe)? driver,
  List<Observation> Function(List<Observation> observations)? corrupt,
}) async {
  final E expected;
  try {
    expected = oracle.model(history);
  } on Object catch (error, stack) {
    _oracleError(oracle, 'model', history, error, stack, seed);
  }
  var observations = await observeHistory(history, driver ?? oracle.driver);
  if (corrupt != null) observations = corrupt(List.unmodifiable(observations));
  final Verdict verdict;
  try {
    verdict = oracle.check(history, List.unmodifiable(observations), expected);
  } on Object catch (error, stack) {
    _oracleError(oracle, 'check', history, error, stack, seed);
  }
  return Judgement(observations, verdict);
}

Never _oracleError(
  Oracle<Object?, Object?> oracle,
  String part,
  Object? history,
  Object error,
  StackTrace stack,
  int? seed,
) => Error.throwWithStackTrace(
  OracleError(
    lawId: oracle.id,
    part: part,
    history: history,
    cause: error,
    replay: replayLine(oracle, seed: seed),
  ),
  stack,
);

/// Judges [history] and throws an [OracleViolation] if the law is broken.
Future<void> checkHistory<H, E>(
  Oracle<H, E> oracle,
  H history, {
  int? seed,
  String? Function(String failure)? firstFailure,
}) async {
  final judgement = await judge(oracle, history, seed: seed);
  if (judgement.verdict case final Violation violation) {
    throw OracleViolation(
      lawId: oracle.id,
      law: oracle.law,
      violation: violation,
      history: history,
      observations: judgement.observations,
      replay: replayLine(oracle, seed: seed),
      firstFailure: firstFailure?.call(
        'checkpoint ${show(violation.checkpoint)}, ${violation.difference}, '
        'history ${show(history)}',
      ),
    );
  }
}

/// Runs each of [histories] twice and fails if the observations differ.
Future<void> checkDeterminism<H, E>(
  Oracle<H, E> oracle,
  Iterable<H> histories,
) async {
  for (final history in histories) {
    final first = await observeHistory(history, oracle.driver);
    final second = await observeHistory(history, oracle.driver);
    final difference = firstDifference(_pairs(second), _pairs(first));
    if (difference != null) {
      fail(
        [
          "determinism: law '${oracle.id}' observed history ${show(history)} differently on a second run, $difference (observations are (checkpoint, value) pairs).",
          '  The driver must observe the same values for the same history.',
          '  first: ${show(first)}',
          '  second: ${show(second)}',
          '  replay: ${replayLine(oracle)}',
        ].join('\n'),
      );
    }
  }
}

List<(String, Object?)> _pairs(List<Observation> observations) => [
  for (final o in observations) (o.checkpoint, o.value),
];

/// Checks that the law rejects [calibration]'s wrong answer for the right
/// reason. Fails with one of three distinct messages, or prints a pass line.
Future<void> checkCalibration<H, E>(
  Oracle<H, E> oracle,
  Calibration<H> calibration,
) async {
  final subject = "calibration '${calibration.name}' of law '${oracle.id}'";
  final history = '  history: ${show(calibration.history)}';
  final replay = '  replay: ${replayLine(oracle)}';
  final clean = await judge(oracle, calibration.history);
  if (clean.verdict case final Violation violation) {
    fail(
      [
        '$subject: the clean history failed, so the premise is broken.',
        '  Fix the calibration history or the oracle first.',
        '  violation: $violation',
        history,
        replay,
      ].join('\n'),
    );
  }
  final wrong = await judge(
    oracle,
    calibration.history,
    driver: calibration.driver,
    corrupt: calibration.corrupt,
  );
  final wanted =
      '${calibration.checkpoint == null ? 'any checkpoint' : "checkpoint '${calibration.checkpoint}'"}'
      ' and a difference matching ${_showPattern(calibration.difference)}';
  switch (wrong.verdict) {
    case Pass():
      fail(
        [
          '$subject: the check passed the wrong answer.',
          '  The law should reject it at $wanted.',
          '  observations: ${show(wrong.observations)}',
          history,
          replay,
        ].join('\n'),
      );
    case final Violation v
        when (calibration.checkpoint != null &&
                v.checkpoint != calibration.checkpoint) ||
            calibration.difference.allMatches(v.difference).isEmpty:
      fail(
        [
          '$subject: the check rejected the wrong answer for the wrong reason.',
          '  wanted: $wanted',
          "  got: checkpoint '${v.checkpoint}': ${v.difference}",
          history,
          replay,
        ].join('\n'),
      );
    case final Violation v:
      // Deliberate output: the pass is the fourth calibration outcome, and
      // like the other three it reports which law fired and why.
      // ignore: avoid_print
      print(
        "$subject: the right law fired at '${v.checkpoint}': "
        '${v.difference}',
      );
  }
}

/// Registers the plain units of a property, in order: `example: <label>`
/// for each of [examples], `determinism` over the first three examples, and
/// `calibration: <name>` for each of [calibrations].
///
/// [register] declares one test named `name` that runs `unit` on the oracle:
/// with `test` for `oracleProperty`, or with `testWidgets` and an oracle bound
/// to the tester for `oracleWidgetProperty`.
void registerUnits<H, E>(
  void Function(String name, Future<void> Function(Oracle<H, E> oracle) unit)
  register, {
  required List<H> examples,
  required String Function(H history)? label,
  required List<Calibration<H>> calibrations,
}) {
  for (final history in examples) {
    register(
      'example: ${label?.call(history) ?? show(history)}',
      (oracle) => checkHistory(oracle, history),
    );
  }
  if (examples.isNotEmpty) {
    register(
      'determinism',
      (oracle) => checkDeterminism(oracle, examples.take(3)),
    );
  }
  for (final calibration in calibrations) {
    register(
      'calibration: ${calibration.name}',
      (oracle) => checkCalibration(oracle, calibration),
    );
  }
}

/// The body of a generated campaign with [seed]: it judges each history on
/// the oracle it is given and, before the first, prints the seed and the
/// replay line.
Future<void> Function(Oracle<H, E> oracle, H history) campaignBody<H, E>(
  int seed,
) {
  var announced = false;
  String? originalFailure;
  // Hegel can ask for more draws to reproduce a failure even without
  // shrinking. A mutant needs just the first failing judgement.
  (Object, StackTrace)? failure;
  return (oracle, history) async {
    if (failure case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
    if (!announced) {
      announced = true;
      // Deliberate output: sibyl prints every campaign's seed and replay
      // line, so a failure, or a flaky pass, can be rerun exactly.
      // ignore: avoid_print
      print(
        "sibyl: law '${oracle.id}' generated campaign, seed $seed; "
        'replay: ${replayLine(oracle, seed: seed)}',
      );
    }
    try {
      await checkHistory(
        oracle,
        history,
        seed: seed,
        firstFailure: (failure) {
          originalFailure ??= failure;
          return originalFailure == failure ? null : originalFailure;
        },
      );
    } on Object catch (error, stack) {
      if (Zone.current[#sibylGapsMutant] == true) failure = (error, stack);
      rethrow;
    }
  };
}

String _showPattern(Pattern pattern) =>
    pattern is RegExp ? '/${pattern.pattern}/' : show(pattern);

/// The shell command that reruns and verifies the current test.
String replayLine(Oracle<Object?, Object?> oracle, {int? seed}) {
  String? name;
  try {
    name = TestHandle.current.name;
  } on OutsideTestException {
    name = null;
  }
  final runner =
      oracle.runner == 'dart' && Platform.environment['FLUTTER_TEST'] == 'true'
      ? 'flutter'
      : oracle.runner;
  if (oracle.suitePath case final path? when name != null) {
    return [
      'dart run sibyl:replay',
      runner,
      _shellQuote(path),
      _shellQuote(name, always: true),
      if (seed != null) '$seed',
    ].join(' ');
  }
  return [
    if (seed != null) 'SIBYL_SEED=$seed',
    runner,
    'test',
    if (oracle.suitePath case final path?) _shellQuote(path),
    if (name != null) ...['--plain-name', _shellQuote(name, always: true)],
  ].join(' ');
}

String _shellQuote(String text, {bool always = false}) {
  if (!always && RegExp(r'^[\w./-]+$').hasMatch(text)) return text;
  if (Platform.isWindows) return "'${text.replaceAll("'", "''")}'";
  return "'${text.replaceAll("'", r"'\''")}'";
}

final _fileFrame = RegExp(r'\((file:///.*?):\d+(?::\d+)?\)');

/// The first `file:` frame of [trace] (the test file that declared an
/// oracle), relative to the current directory when it lies below it.
String? callerSuitePath(StackTrace trace) {
  final match = _fileFrame.firstMatch(trace.toString());
  if (match == null) return null;
  final path = Uri.parse(match[1]!).toFilePath();
  final root = '${Directory.current.path}${Platform.pathSeparator}';
  return path.startsWith(root) ? path.substring(root.length) : path;
}
