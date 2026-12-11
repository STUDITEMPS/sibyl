import 'dart:async';

import 'package:sibyl/src/calibration.dart';
import 'package:sibyl/src/history_source.dart';
import 'package:sibyl/src/law.dart';
import 'package:sibyl/src/runner.dart';
import 'package:sibyl/src/verdict.dart';
import 'package:test/test.dart';

/// Declares one law as a group of tests named [id].
///
/// - `example: <label>`: one test per history in [examples]; it throws an
///   `OracleViolation` when the law is broken.
/// - `determinism`: runs the first three examples twice and fails if the
///   driver observes different values.
/// - `calibration: <name>`: one test per calibration.
/// - `generated`: one campaign of up to [runs] histories from [generated].
///   Its seed is random and printed, or taken from `SIBYL_SEED=<n>`; the
///   replay line of a failure carries it.
///
/// [owns] lists, as string literals, the code this oracle judges:
/// `'lib/x.dart'`, `'lib/x.dart#Name'` or `'lib/x.dart#Class.member'`. It is
/// read by `sibyl_gaps`, not at run time.
///
/// [model] and [check] must be pure. A driver throw becomes a `throws`
/// observation, so [model] must accept a truncated trace.
void oracleProperty<H, E>({
  required String id,
  required Law law,
  required List<String> owns,
  List<H> examples = const [],
  String Function(H history)? label,
  HistorySource<H>? generated,
  int runs = 100,
  required E Function(H history) model,
  required FutureOr<void> Function(H history, Observe observe) driver,
  required Verdict Function(
    H history,
    List<Observation> observations,
    E expected,
  )
  check,
  List<Calibration<H>> calibrations = const [],
}) {
  final oracle = Oracle<H, E>(
    id: id,
    law: law,
    model: model,
    driver: driver,
    check: check,
    suitePath: callerSuitePath(StackTrace.current),
  );
  group(id, () {
    registerUnits<H, E>(
      (name, unit) => test(name, () => unit(oracle)),
      examples: examples,
      label: label,
      calibrations: calibrations,
    );
    if (generated != null) {
      final seed = campaignSeed();
      final body = campaignBody<H, E>(seed);
      generated.registerCampaign(
        name: 'generated',
        seed: seed,
        runs: runs,
        body: (history) => body(oracle, history),
      );
    }
  });
}
