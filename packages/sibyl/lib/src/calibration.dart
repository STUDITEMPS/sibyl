import 'dart:async';

import 'package:sibyl/src/law.dart';

/// Proves that a law rejects a known wrong answer, for the right reason.
///
/// The clean [history] must pass. A second run then feeds the check a wrong
/// answer, made by exactly one of [corrupt] (rewrites the observations) or
/// [driver] (a deliberately broken driver). The check must reject it with a
/// violation whose difference matches [difference] and, when given, whose
/// checkpoint equals [checkpoint].
final class Calibration<H>({
  required final String name,
  required final H history,
  required final Pattern difference,
  final String? checkpoint,
  final List<Observation> Function(List<Observation> observations)? corrupt,
  final FutureOr<void> Function(H history, Observe observe)? driver,
}) {
  this {
    if ((corrupt == null) == (driver == null)) {
      throw ArgumentError(
        "Calibration '$name' needs exactly one of corrupt or driver.",
      );
    }
  }
}
