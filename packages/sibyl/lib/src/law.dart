import 'package:sibyl/src/show.dart';

/// A behaviour rule that an oracle property enforces.
final class const Law({
  /// What must hold, in one sentence.
  required final String statement,

  /// Where the rule comes from: docs, dartdoc, a spec or an issue.
  required final String authority,

  /// What the law deliberately does not cover.
  required final String limits,
});

/// Records an observation at a named checkpoint.
typedef Observe = void Function(String checkpoint, Object? value);

/// A value the driver observed at a checkpoint while running production.
final class const Observation(final String checkpoint, final Object? value) {
  @override
  String toString() => '$checkpoint: ${show(value)}';
}
