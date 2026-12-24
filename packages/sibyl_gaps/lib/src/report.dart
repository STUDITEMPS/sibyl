import 'dart:convert';

import 'package:sibyl_gaps/src/errors.dart';
import 'package:sibyl_gaps/src/owns.dart';

/// The statuses of a mutant, as `mutation.json` spells them.
const killed = 'Killed';
const survived = 'Survived';
const timeout = 'Timeout';
const compileError = 'CompileError';

/// One mutant of a `mutation.json` report.
final class const Mutant({
  /// Relative to the package, with `/`.
  required final String file,

  /// 1-based line and column of the start of the change.
  required final int line,
  required final int column,
  required final String mutatorName,
  required final String replacement,

  /// [killed], [survived], [timeout] or [compileError].
  required final String status,

  /// The text the change replaces, when the report has the file's source.
  final String? original,
  final String? key,

  /// Progress at Sibyl's ten-second limit. External timeouts may have
  /// no known cause or budget.
  final int? testsStarted,
  final int? testsCompleted,
  final int? testsTotal,
  final String? replay,
  int? endLine,
  int? endColumn,
}) {
  /// 1-based line and column just after the end of the change.
  final int endLine = endLine ?? line;
  final int endColumn = endColumn ?? column;

  /// `'<original>' -> '<replacement>'`, or `'<replacement>'` without
  /// [original], on one line.
  String get change => original == null
      ? "'${_oneLine(replacement)}'"
      : "'${_oneLine(original!)}' -> '${_oneLine(replacement)}'";

  String get place => '$file:L$line:C$column';

  Map<String, Object> toJson() => {
    'file': file,
    'line': line,
    'column': column,
    'mutatorName': mutatorName,
    'replacement': replacement,
    'original': ?original,
  };
}

/// The mutants of a `mutation.json` report ([text], the
/// mutation-testing-elements schema), in its order.
///
/// Throws an [InternalError] when [text] is not such a report, or has a
/// mutant whose status is not one of a finished run (such as `Pending`).
List<Mutant> parseReport(String text) => [
  for (final MapEntry(key: file, value: entry) in _files(text).entries)
    ..._mutantsOf(file, entry),
];

Map<String, Object?> _files(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException catch (error) {
    throw InternalError('the mutation report is not JSON: ${error.message}');
  }
  if (decoded case {'files': final Map<String, Object?> files}) {
    return files;
  }
  throw const InternalError('the mutation report has no "files" object');
}

const _statuses = {killed, survived, timeout, compileError};

List<Mutant> _mutantsOf(String file, Object? entry) {
  if (entry case {'mutants': final List<Object?> mutants}) {
    final source = switch (entry) {
      {'source': final String source} when source.isNotEmpty => source,
      _ => null,
    };
    return [
      for (final (index, mutant) in mutants.indexed)
        _mutant(file, index, mutant, source),
    ];
  }
  throw InternalError('the mutation report has no mutants list for $file');
}

Mutant _mutant(String file, int index, Object? json, String? source) {
  if (json case {
    'mutatorName': final String mutatorName,
    'replacement': final String replacement,
    'status': final String status,
    'location': {'start': {'line': final int line, 'column': final int column}},
  }) {
    if (!_statuses.contains(status)) {
      throw InternalError(
        'mutant $index of $file has status $status; a finished run has '
        'only ${_statuses.join(', ')}',
      );
    }
    final (endLine, endColumn) = switch (json) {
      {
        'location': {
          'end': {'line': final int line, 'column': final int column},
        },
      } =>
        (line, column),
      _ => (line, column),
    };
    final start = _offset(source, line, column);
    final end = _offset(source, endLine, endColumn);
    return Mutant(
      file: file,
      line: line,
      column: column,
      endLine: endLine,
      endColumn: endColumn,
      mutatorName: mutatorName,
      replacement: replacement,
      status: status,
      testsStarted: switch (json) {
        {'statusReason': 'out of time', 'testsStarted': final int n} => n,
        _ => null,
      },
      testsCompleted: switch (json['testsCompleted']) {
        final int n => n,
        _ => null,
      },
      testsTotal: switch (json['testsTotal']) {
        final int n => n,
        _ => null,
      },
      original: start != null && end != null && start <= end
          ? source!.substring(start, end)
          : null,
    );
  }
  throw InternalError('mutant $index of $file is not a report mutant');
}

/// The offset in [source] of 1-based [line] and [column], or `null`.
int? _offset(String? source, int line, int column) {
  if (source == null || line < 1 || column < 1) return null;
  var start = 0;
  for (var l = 1; l < line; l++) {
    start = source.indexOf('\n', start);
    if (start < 0) return null;
    start++;
  }
  final offset = start + column - 1;
  return offset <= source.length ? offset : null;
}

/// A mutant that survived or ran out of time inside an owned range, with the ids of the
/// oracles whose ranges contain it.
final class const Gap(final Mutant mutant, final List<String> owners) {
  /// The greppable line:
  ///
  /// ```text
  /// sibyl_gaps: gap survived lib/x.dart:L12 <mutatorName> '<original>' -> '<replacement>' owners=<id>[,<id>]
  /// ```
  String get line =>
      'sibyl_gaps: gap ${mutant.status == timeout ? 'timeout' : 'survived'} ${mutant.place} ${mutant.mutatorName} '
      '${mutant.change} owners=${owners.join(',')}';

  /// What to do about it.
  String get directive {
    if (mutant.status == timeout) {
      final progress = switch (mutant) {
        Mutant(testsCompleted: final int ran, testsTotal: final int total) =>
          '$ran of $total reaching tests completed',
        _ => '${mutant.testsStarted} tests started',
      };
      return 'Out of time after 10 s ($progress). '
          'Add an earlier example that reaches '
          'line ${mutant.line}, improve the generator or add a check that rejects the change.';
    }
    final laws = owners.map((id) => '`$id`').join(' or ');
    return 'Add a history that reaches line ${mutant.line} and an observation '
        'the change alters, then make law $laws reject it — or delete the '
        'code if it is dead.';
  }

  Map<String, Object> toJson() => {
    ...mutant.toJson(),
    'key': ?mutant.key,
    if (mutant.status == timeout) ...{
      'cause': 'out of time',
      'testsStarted': ?mutant.testsStarted,
      'testsCompleted': ?mutant.testsCompleted,
      'testsTotal': ?mutant.testsTotal,
      'replay': ?mutant.replay,
    },
    'owners': owners,
    'directive': directive,
  };
}

/// What a run found, by class.
final class const GapReport({
  /// The oracles ran once on unchanged code. No coverage verdict is available.
  final bool noMutants = false,

  /// Survivors and timeouts inside an owned range. Only these fail the run.
  required final List<Gap> gaps,

  /// Survivors in an owned file, outside every owned range. Info only.
  required final List<Mutant> outsideOwned,

  /// Timeouts outside owned ranges or without a known budget.
  required final List<Mutant> indeterminate,

  /// Counted only: nothing was evaluated.
  required final int compileErrors,
  required final int killed,

  /// `lib/` files, and files of the report, that no oracle owns. Sorted.
  required final List<String> unowned,
}) {
  /// 1 when owned survivors or timeouts remain, else 0.
  int get exitCode => gaps.isEmpty ? 0 : 1;
}

/// Sorts [mutants] into classes by the code [owned] claims.
///
/// [libFiles] are the `lib/` files of the package; those that no oracle
/// owns are [GapReport.unowned]. So is a file of the report that no oracle
/// owns, and its mutants are not classified.
GapReport classify(
  List<Mutant> mutants,
  List<OwnedRange> owned, {
  Iterable<String> libFiles = const [],
  bool noMutants = false,
}) {
  final ownedFiles = {for (final range in owned) range.file};
  final unowned = <String>{
    for (final file in libFiles)
      if (!ownedFiles.contains(file)) file,
  };
  final gaps = <Gap>[];
  final outsideOwned = <Mutant>[];
  final indeterminate = <Mutant>[];
  var compileErrors = 0;
  var killedCount = 0;
  for (final mutant in mutants) {
    if (!ownedFiles.contains(mutant.file)) {
      unowned.add(mutant.file);
      continue;
    }
    switch (mutant.status) {
      case killed:
        killedCount++;
      case compileError:
        compileErrors++;
      case timeout when mutant.testsStarted == null:
        indeterminate.add(mutant);
      case timeout || survived:
        final owners = {
          for (final range in owned)
            if (range.contains(mutant.file, mutant.line)) range.id,
        }.toList()..sort();
        if (owners.isEmpty) {
          (mutant.status == timeout ? indeterminate : outsideOwned).add(mutant);
        } else {
          gaps.add(Gap(mutant, owners));
        }
    }
  }
  return GapReport(
    noMutants: noMutants,
    gaps: gaps,
    outsideOwned: outsideOwned,
    indeterminate: indeterminate,
    compileErrors: compileErrors,
    killed: killedCount,
    unowned: unowned.toList()..sort(),
  );
}

const _baselineOnly =
    'Oracles passed once (--no-mutants). Mutation coverage was not tested.';

/// The lines for stdout: each gap with its directive, then the other
/// classes, the unowned warnings and a count line.
List<String> renderLines(GapReport report) => [
  for (final gap in report.gaps) ...[gap.line, '  ${gap.directive}'],
  for (final mutant in report.outsideOwned)
    'sibyl_gaps: outside-owned ${_describe(mutant)}',
  for (final mutant in report.indeterminate)
    'sibyl_gaps: indeterminate ${_describe(mutant)} (Timeout)',
  for (final file in report.unowned.take(_unownedShown))
    'sibyl_gaps: warning: unowned $file: no oracle owns it',
  if (report.unowned.length > _unownedShown)
    'sibyl_gaps: warning: ${report.unowned.length - _unownedShown} more unowned file(s), listed in summary.md',
  if (report.noMutants)
    'sibyl_gaps: $_baselineOnly'
  else
    'sibyl_gaps: ${_counts(report)}',
];

/// How many unowned files [renderLines] names; summary.md lists them all.
const _unownedShown = 10;

/// The text of `summary.md`.
String renderSummary(GapReport report, {String? selection}) {
  final out = StringBuffer()
    ..writeln('# sibyl_gaps summary')
    ..writeln();
  if (report.noMutants) {
    out.writeln(_baselineOnly);
    _section(out, 'Unowned files', report.unowned);
    return out.toString();
  }
  if (selection != null) {
    out
      ..writeln(selection)
      ..writeln();
  }
  out
    ..writeln('| Class | Count |')
    ..writeln('|---|---|')
    ..writeln(
      '| gap survived | ${report.gaps.where((g) => g.mutant.status == survived).length} |',
    )
    ..writeln(
      '| gap timeout | ${report.gaps.where((g) => g.mutant.status == timeout).length} |',
    )
    ..writeln('| outside-owned | ${report.outsideOwned.length} |')
    ..writeln('| indeterminate | ${report.indeterminate.length} |')
    ..writeln('| compile-error | ${report.compileErrors} |')
    ..writeln('| killed | ${report.killed} |')
    ..writeln('| unowned files | ${report.unowned.length} |');
  if (report.gaps.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Gaps')
      ..writeln();
    for (final gap in report.gaps) {
      out
        ..writeln('- `${gap.line}`')
        ..writeln('  ${gap.directive}');
      if (gap.mutant.replay case final replay?) {
        out
          ..writeln('  Time the pending test on unchanged code:')
          ..writeln()
          ..writeln('  ```sh')
          ..writeln('  $replay')
          ..writeln('  ```');
      }
    }
  }
  _section(out, 'Outside owned ranges', report.outsideOwned.map(_describe));
  _section(out, 'Indeterminate (Timeout)', report.indeterminate.map(_describe));
  _section(out, 'Unowned files', report.unowned);
  return out.toString();
}

/// The text of `gaps.json`.
String renderGapsJson(GapReport report, {String? package, String? selection}) {
  final json = {
    'version': 1,
    if (report.noMutants) 'noMutants': true,
    'package': ?package,
    'selection': ?selection,
    'counts': {
      'gaps': report.gaps.length,
      'outsideOwned': report.outsideOwned.length,
      'indeterminate': report.indeterminate.length,
      'compileErrors': report.compileErrors,
      'killed': report.killed,
      'unowned': report.unowned.length,
    },
    'gaps': [for (final gap in report.gaps) gap.toJson()],
    'outsideOwned': [for (final mutant in report.outsideOwned) mutant.toJson()],
    'indeterminate': [
      for (final mutant in report.indeterminate) mutant.toJson(),
    ],
    'unowned': report.unowned,
  };
  return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
}

void _section(StringBuffer out, String title, Iterable<String> items) {
  if (items.isEmpty) {
    return;
  }
  out
    ..writeln()
    ..writeln('## $title')
    ..writeln();
  for (final item in items) {
    out.writeln('- `$item`');
  }
}

String _describe(Mutant mutant) =>
    '${mutant.place} ${mutant.mutatorName} ${mutant.change}';

String _counts(GapReport report) =>
    '${report.gaps.length} gap(s), '
    '${report.outsideOwned.length} outside-owned, '
    '${report.indeterminate.length} indeterminate, '
    '${report.compileErrors} compile-error, '
    '${report.killed} killed, '
    '${report.unowned.length} unowned file(s)';

/// [text] on one line: a line break as `\n`.
String _oneLine(String text) =>
    text.replaceAll('\r', r'\r').replaceAll('\n', r'\n');
