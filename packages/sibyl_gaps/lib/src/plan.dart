import 'dart:convert';

import 'package:sibyl_gaps/src/errors.dart';
import 'package:sibyl_gaps/src/owns.dart';

/// One file of a [MutantPlan] and the test files that judge it.
final class const PlanTarget({
  /// Relative to the package, with `/`.
  required final String file,

  /// Relative to the package, with `/`, sorted.
  required final List<String> tests,
}) {
  Map<String, Object> toJson() => {'file': file, 'tests': tests};
}

/// Which files to mutate, and with which tests.
final class const MutantPlan(
  /// Sorted by file.
  final List<PlanTarget> targets,
) {
  /// The files of [targets], in order.
  List<String> get files => [for (final target in targets) target.file];

  /// The test files of all [targets], each once, sorted.
  List<String> get tests =>
      {for (final target in targets) ...target.tests}.toList()..sort();

  /// `{"version": 1, "targets": [{"file": ..., "tests": [...]}]}`.
  Map<String, Object> toJson() => {
    'version': 1,
    'targets': [for (final target in targets) target.toJson()],
  };

  /// The text of `plan.json`.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
}

/// The plan for [owned]: each owned file, with the test files
/// of every oracle that owns part of it, files and tests sorted.
///
/// Throws a [Refusal] when nothing is owned.
MutantPlan buildPlan(List<OwnedRange> owned) {
  if (owned.isEmpty) {
    throw const Refusal(
      'no oracle owns any code',
      fix:
          "give an oracleProperty in test/**/*_test.dart an owns: entry, "
          "e.g. owns: const ['lib/x.dart#Name']",
    );
  }
  final testsByFile = <String, Set<String>>{};
  for (final range in owned) {
    (testsByFile[range.file] ??= {}).add(range.testFile);
  }
  final files = testsByFile.keys.toList()..sort();
  return MutantPlan([
    for (final file in files)
      PlanTarget(file: file, tests: testsByFile[file]!.toList()..sort()),
  ]);
}
