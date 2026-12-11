/// The run was refused: the input is not something sibyl_gaps can judge.
///
/// It ends the CLI with [exitCode] 2. [fix] says what to change.
final class const Refusal(final String message, {required final String fix})
    implements Exception {
  int get exitCode => 2;

  @override
  String toString() => 'sibyl_gaps: refused: $message\nfix: $fix';
}

/// Something sibyl_gaps relies on did not hold, such as the shape of a
/// `mutation.json` report. It ends the CLI with [exitCode] 3.
final class const InternalError(final String message) implements Exception {
  int get exitCode => 3;

  @override
  String toString() => 'sibyl_gaps: internal error: $message';
}
