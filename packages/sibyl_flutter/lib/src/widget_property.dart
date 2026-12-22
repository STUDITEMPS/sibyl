import 'dart:async';
import 'dart:ffi' show Abi;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hegeltest_flutter/hegeltest_flutter.dart';
import 'package:sibyl/hegel.dart';
import 'package:sibyl/runner.dart';
import 'package:sibyl/sibyl.dart';

/// Declares one law over a widget as a group of tests named [id].
///
/// It takes the same options as `oracleProperty`, with two differences:
/// [driver] receives the test's [WidgetTester], and [generated] is a hegel
/// [Generator], because only hegel's `hegelFlutterWidgetTest` hands a
/// generated history a [WidgetTester].
///
/// - `example: <label>`, `determinism` and `calibration: <name>` run in
///   `testWidgets`.
/// - `generated` runs up to [runs] histories in `hegelFlutterWidgetTest`.
///   Its seed is random and printed, or taken from `SIBYL_SEED=<n>`. On an
///   ABI without libhegel it is skipped with the reason; [abi] overrides
///   `Abi.current()` in tests.
///
/// Every driver run starts from an empty widget tree, so a second run in the
/// same test (determinism, calibration) does not inherit widget state. A
/// framework exception caught by the tester during the run (a build or
/// layout error) is production behaviour: it becomes a `throws` observation,
/// like a driver throw. When both happen, both are recorded, the framework
/// exception first.
///
/// A calibration's `driver:` is a plain `(history, observe)` function and
/// gets no [WidgetTester]: it fakes the wrong observations directly. Use
/// `corrupt:` to derive them from a real widget run.
///
/// [model] and [check] must be pure, and [model] must accept a truncated
/// trace.
void oracleWidgetProperty<H, E>({
  required String id,
  required Law law,
  required List<String> owns,
  List<H> examples = const [],
  String Function(H history)? label,
  Generator<H>? generated,
  int runs = 100,
  required E Function(H history) model,
  required Future<void> Function(
    WidgetTester tester,
    H history,
    Observe observe,
  )
  driver,
  required Verdict Function(
    H history,
    List<Observation> observations,
    E expected,
  )
  check,
  List<Calibration<H>> calibrations = const [],
  @visibleForTesting Abi? abi,
}) {
  final suitePath = callerSuitePath(StackTrace.current);
  Oracle<H, E> oracle(WidgetTester tester) => Oracle<H, E>(
    id: id,
    law: law,
    model: model,
    driver: (history, observe) async {
      await tester.pumpWidget(SizedBox.shrink(key: UniqueKey()));
      try {
        await driver(tester, history, observe);
      } on Object {
        // The driver's throw becomes the final `throws` observation; keep a
        // framework exception the tester caught before it as its own.
        if (tester.takeException() case final Object framework) {
          observe('throws', '${framework.runtimeType}: $framework');
        }
        rethrow;
      }
      if (tester.takeException() case final Object framework) throw framework;
    },
    check: check,
    suitePath: suitePath,
    runner: 'flutter',
  );

  group(id, () {
    registerUnits<H, E>(
      (name, unit) => testWidgets(name, (tester) => unit(oracle(tester))),
      examples: examples,
      label: label,
      calibrations: calibrations,
    );
    if (generated != null) {
      final seed = campaignSeed();
      final body = campaignBody<H, E>(seed);
      registerHegelCampaign(
        'generated',
        abi ?? Abi.current(),
        (name, timeout) => hegelFlutterWidgetTest(
          name,
          (tc, tester) =>
              body(oracle(tester), tc.draw<H>(generated, label: 'history')),
          seed: seed,
          testCases: runs,
          // The gaps driver sets this only inside a mutant copy. Ordinary
          // campaigns and the unchanged baseline keep hegel's full diagnostics.
          phases: Zone.current[#sibylGapsMutant] == true
              ? (Phase.values.toSet()..remove(Phase.shrink))
              : null,
          reportMultipleFailures: Zone.current[#sibylGapsMutant] == true
              ? false
              : null,
          // hegel keys its failure database by the description, and every
          // campaign is named `generated`; add the suite path and id so
          // properties don't replay each other's examples. The full test
          // name is unknown when the test is declared.
          databaseKey: [?suitePath, id, name].join(' '),
          timeout: timeout,
        ),
      );
    }
  });
}
