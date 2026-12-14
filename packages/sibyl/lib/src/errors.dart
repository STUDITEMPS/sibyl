import 'package:sibyl/src/law.dart';
import 'package:sibyl/src/show.dart';
import 'package:sibyl/src/verdict.dart';

/// Production broke a law: the check returned a [Violation].
///
/// [toString] carries everything needed to triage and replay the failure,
/// because engines such as hegel keep only the failure's string.
final class const OracleViolation({
  required final String lawId,
  required final Law law,
  required final Violation violation,
  required final Object? history,
  required final List<Observation> observations,

  /// The shell command that reruns the failing test.
  required final String replay,
  final String? firstFailure,
}) implements Exception {
  @override
  String toString() => [
    "OracleViolation: law '$lawId' violated at checkpoint '${violation.checkpoint}'",
    '  law: ${law.statement}',
    '  difference: ${violation.difference}',
    '  actual: ${show(violation.actual)}',
    '  expected: ${show(violation.expected)}',
    '  history: ${show(history)}',
    '  observations: ${show(observations)}',
    if (firstFailure != null) '  first failure: $firstFailure',
    '  replay: $replay',
  ].join('\n');
}

/// The oracle itself is broken: its model or check threw.
///
/// This is a bug in the test, not a law violation.
final class const OracleError({
  required final String lawId,

  /// Which part of the oracle threw: `model` or `check`.
  required final String part,
  required final Object? history,
  required final Object cause,
  required final String replay,
}) implements Exception {
  @override
  String toString() => [
    "OracleError: the $part of law '$lawId' threw: $cause",
    '  This is a bug in the oracle, not a law violation.',
    '  history: ${show(history)}',
    '  replay: $replay',
  ].join('\n');
}
