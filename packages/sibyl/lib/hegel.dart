/// The hegel engine for sibyl's generated campaigns.
///
/// This is the only sibyl library that imports `package:hegeltest`. It
/// re-exports hegel's generators, so an oracle file needs no direct
/// `hegeltest` dependency: sibyl pins the hegel version it was built against.
library;

import 'dart:async';
import 'dart:ffi' show Abi;

import 'package:hegeltest/hegeltest.dart';
import 'package:meta/meta.dart';
import 'package:sibyl/src/history_source.dart';
import 'package:test/test.dart';
import 'package:test_api/hooks.dart';

export 'package:hegeltest/generators.dart';

/// Histories drawn from [generator] by hegel, shrunk by hegel on failure.
///
/// On an ABI without a bundled libhegel (see [hegelUnsupportedReason]) the
/// campaign is registered as skipped; examples and calibrations still run.
/// [abi] overrides `Abi.current()` in tests.
HistorySource<H> hegelHistories<H>(
  Generator<H> generator, {
  @visibleForTesting Abi? abi,
}) => _HegelHistories(generator, abi ?? Abi.current());

/// Why hegel cannot run on [abi], or null when it can.
String? hegelUnsupportedReason(Abi abi) =>
    _supported.contains(abi) ? null : 'hegel has no native library for $abi';

const _supported = {
  Abi.macosArm64,
  Abi.linuxX64,
  Abi.linuxArm64,
  Abi.windowsX64,
  Abi.windowsArm64,
};

/// Registers the campaign test [name] through [register], which declares it
/// with `test` or `testWidgets` and the given [Timeout]. When hegel has no
/// native library for [abi], it registers [name] as a test skipped with the
/// reason instead.
void registerHegelCampaign(
  String name,
  Abi abi,
  void Function(String name, Timeout timeout) register,
) {
  final skip = hegelUnsupportedReason(abi);
  if (skip != null) {
    // `testWidgets` takes only a bool skip; `test` carries the reason.
    test(name, () {}, skip: skip);
    return;
  }
  register(name, const Timeout(Duration(minutes: 10)));
}

/// Runs a hegel campaign inside the current test: up to [runs] histories
/// drawn from [generator] with [seed], each passed to [body].
Future<void> _runCampaign<H>(
  Generator<H> generator, {
  required int seed,
  required int runs,
  required FutureOr<void> Function(H history) body,
}) => HegelRunner().run(
  (TestCase tc) => body(tc.draw<H>(generator, label: 'history')),
  seed: seed,
  testCases: runs,
  // The gaps driver sets this only inside a mutant copy. Ordinary
  // campaigns and the unchanged baseline keep hegel's full diagnostics.
  phases: Zone.current[#sibylGapsMutant] == true
      ? (Phase.values.toSet()..remove(Phase.shrink))
      : null,
  reportMultipleFailures: Zone.current[#sibylGapsMutant] == true ? false : null,
  // Every campaign is named `generated`; key hegel's failure database by the
  // full test name so properties don't replay each other's examples.
  databaseKey: TestHandle.current.name,
);

final class _HegelHistories<H>(final Generator<H> generator, final Abi abi)
    implements HistorySource<H> {
  @override
  void registerCampaign({
    required String name,
    required int seed,
    required int runs,
    required FutureOr<void> Function(H history) body,
  }) => registerHegelCampaign(
    name,
    abi,
    (name, timeout) => test(
      name,
      () => _runCampaign(generator, seed: seed, runs: runs, body: body),
      timeout: timeout,
    ),
  );
}
