import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:sibyl_gaps/src/background.dart';
import 'package:sibyl_gaps/src/engine.dart';
import 'package:sibyl_gaps/src/errors.dart';
import 'package:sibyl_gaps/src/owns.dart';
import 'package:sibyl_gaps/src/plan.dart';
import 'package:sibyl_gaps/src/report.dart';

/// What `sibyl_gaps` was asked to do.
final class const GapsOptions({
  /// The package directory.
  required final String package,

  /// The one owned `lib/` file to mutate, relative to [package].
  final String? only,

  /// Run the selected oracles once without measuring mutation coverage.
  final bool noMutants = false,

  /// Completed report directory whose surviving mutants to judge again.
  final String? gapsOf,

  /// Where the reports go; a fresh temp dir when `null`.
  final String? out,

  /// Overrides `FLUTTER_ROOT` and the Flutter root derived from the Dart
  /// executable.
  final String? flutterRoot,
});

/// The argument parser of the CLI.
ArgParser gapsArgParser() => ArgParser()
  ..addOption('package', help: 'The package whose oracles are judged.')
  ..addOption('only', help: 'Mutate only this owned lib/ file.')
  ..addFlag(
    'no-mutants',
    negatable: false,
    help: 'Run the selected oracles once without testing coverage. Ignores --gaps-of.',
  )
  ..addOption('gaps-of', help: 'Rerun the gaps of an earlier report directory.')
  ..addOption('out', help: 'Where the reports go. Default: a fresh temp dir.')
  ..addOption('flutter-root', help: 'The Flutter SDK of a Flutter package.')
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this help.');

/// Runs the CLI on [args] and returns its exit code: 0 no owned survivors,
/// 1 owned survivors, 2 refused, 3 internal error.
///
/// [environment] and [dartExecutable] default to the real ones; tests
/// replace them.
Future<int> gapsMain(
  List<String> args, {
  Map<String, String>? environment,
  String? dartExecutable,
  StringSink? out,
  StringSink? err,
}) async {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final parser = gapsArgParser();
  final GapsOptions options;
  try {
    if (args.firstOrNull == 'watch' || args.firstOrNull == 'stop') {
      return await controlCheck(args.first, args.sublist(1), stdoutSink);
    }
    final start = args.firstOrNull == 'start';
    final parsed = parser.parse(start ? args.sublist(1) : args);
    if (parsed.flag('help')) {
      stdoutSink
        ..writeln(
          'Usage: sibyl_gaps [start] --package <dir> [--only <lib file>] [--no-mutants] [--gaps-of <dir>] '
          '[--out <dir>] [--flutter-root <dir>]',
        )
        ..writeln(
          '       sibyl_gaps watch --log <path> [--pid <pid>] [--from-line <n>]',
        )
        ..writeln('       sibyl_gaps stop --log <path> [--pid <pid>]')
        ..writeln(parser.usage);
      return 0;
    }
    final package = parsed.option('package');
    if (package == null || parsed.rest.isNotEmpty) {
      throw const FormatException('give --package <dir> and nothing else');
    }
    if (start) return await startCheck(args.sublist(1), stdoutSink);
    options = GapsOptions(
      package: package,
      only: parsed.option('only'),
      noMutants: parsed.flag('no-mutants'),
      gapsOf: parsed.option('gaps-of'),
      out: parsed.option('out'),
      flutterRoot: parsed.option('flutter-root'),
    );
  } on Refusal catch (refusal) {
    stderrSink.writeln(refusal);
    return refusal.exitCode;
  } on IOException catch (error) {
    stderrSink.writeln('sibyl_gaps: refused: $error');
    return 2;
  } on FormatException catch (error) {
    stderrSink
      ..writeln('sibyl_gaps: ${error.message}')
      ..writeln(parser.usage);
    return 2;
  }
  try {
    final report = await findGaps(
      options,
      environment: environment ?? Platform.environment,
      dartExecutable: dartExecutable ?? Platform.resolvedExecutable,
      out: stdoutSink,
      err: stderrSink,
    );
    return report.exitCode;
  } on Refusal catch (refusal) {
    stderrSink.writeln(refusal);
    return refusal.exitCode;
  } on Stopped {
    return 130;
  } on InternalError catch (error) {
    stderrSink.writeln(error);
    return error.exitCode;
  } on Object catch (error, stack) {
    stderrSink
      ..writeln(InternalError('$error'))
      ..writeln(stack);
    return 3;
  }
}

// POSIX file locks exclude other processes, but allow another call in this isolate.
final _activePackages = <String>{};

/// Scans the oracles of [GapsOptions.package], mutation tests the owned
/// ranges with [runMutants] and classifies the mutants. Writes `plan.json`,
/// `mutation.json`, `summary.md` and `gaps.json` to the out dir, and the gap
/// lines to [out].
///
/// Throws a [Refusal] or an [InternalError].
Future<GapReport> findGaps(
  GapsOptions options, {
  required Map<String, String> environment,
  required String dartExecutable,
  required StringSink out,
  required StringSink err,
}) async {
  final package = p.normalize(p.absolute(options.package));
  final pubspec = File(p.join(package, 'pubspec.yaml'));
  if (!pubspec.existsSync()) {
    throw Refusal(
      '$package has no pubspec.yaml',
      fix: 'pass the root directory of a Dart package as --package',
    );
  }
  // Every run shares the generated driver and backups in this package.
  final lockFile = File(
    p.join(package, '.dart_tool', 'sibyl_gaps', 'run.lock'),
  );
  lockFile.parent.createSync(recursive: true);
  const busy = Refusal(
    'another gap check is using this package',
    fix: 'wait for it to finish or stop it with its log',
  );
  final realPackage = Directory(package).resolveSymbolicLinksSync();
  if (!_activePackages.add(realPackage)) throw busy;
  RandomAccessFile? lock;
  try {
    lock = lockFile.openSync(mode: FileMode.append);
    try {
      lock.lockSync();
    } on FileSystemException {
      throw busy;
    }
    final testCommand = testCommandFor(
      pubspec: pubspec.readAsStringSync(),
      flutterRootOption: options.flutterRoot,
      environment: environment,
      dartExecutable: dartExecutable,
    );
    restoreBackups(package);
    final (:owned, :plan, :oracles) = _scan(package, options.only, out);
    final keys = options.noMutants || options.gapsOf == null
        ? null
        : _previousGapKeys(options.gapsOf!, realPackage);
    final unmatched = keys?.toSet();

    final outPath = _outDir(options);
    File(p.join(outPath, 'plan.json')).writeAsStringSync(plan.encode());
    final mutants = await runMutants(
      package: package,
      plan: plan,
      owned: owned,
      testCommand: testCommand,
      flutter: usesFlutter(pubspec.readAsStringSync()),
      outPath: outPath,
      err: err,
      environment: environment,
      noMutants: options.noMutants,
      baselineOracles: keys == null ? oracles : const [],
      selectedKeys: keys,
      unmatchedKeys: unmatched,
    );
    final selection = keys == null
        ? null
        : 'Reran ${keys.length - unmatched!.length} of ${keys.length} earlier '
              'gap(s). ${unmatched.length} had no match in the selected code.';
    if (selection != null) out.writeln('sibyl_gaps: $selection');
    final report = classify(
      mutants,
      owned,
      libFiles: _dartFiles(package, 'lib'),
      noMutants: options.noMutants,
    );
    _writeReports(
      report,
      outPath,
      out,
      package: realPackage,
      selection: selection,
    );
    return report;
  } finally {
    _activePackages.remove(realPackage);
    lock?.closeSync();
  }
}

Set<String> _previousGapKeys(String directory, String package) {
  const fix =
      'pass a completed report directory from this package with mutant keys';
  final Object? report;
  try {
    report = jsonDecode(
      File(p.join(directory, 'gaps.json')).readAsStringSync(),
    );
  } on FileSystemException {
    throw Refusal('--gaps-of $directory has no readable gaps.json', fix: fix);
  } on FormatException {
    throw Refusal('--gaps-of $directory has invalid gaps.json', fix: fix);
  }
  if (report case {'noMutants': true}) {
    throw Refusal(
      '--gaps-of $directory ran with --no-mutants',
      fix: 'pass a report from a run that judged mutants',
    );
  }
  if (report case {
    'version': 1,
    'package': final String reportPackage,
    'gaps': final List<Object?> gaps,
  }) {
    if (reportPackage != package) {
      throw Refusal(
        '--gaps-of $directory is a report of $reportPackage',
        fix: fix,
      );
    }
    final keys = <String>{
      for (final gap in gaps)
        if (gap case {'key': final String key} when key.isNotEmpty) key,
    };
    if (keys.length == gaps.length) return keys;
  }
  throw Refusal('--gaps-of $directory has no complete keyed report', fix: fix);
}

String _outDir(GapsOptions options) => p.normalize(
  (options.out == null
          ? Directory.systemTemp.createTempSync('sibyl_gaps_')
          : (Directory(options.out!)..createSync(recursive: true)))
      .absolute
      .path,
);

/// The owned ranges of the oracles in the `*_test.dart` files of [package],
/// and the plan that mutates them, restricted to [only]. Writes a warning
/// to [out] for each oracle that owns nothing.
({List<OwnedRange> owned, MutantPlan plan, List<OracleOwns> oracles}) _scan(
  String package,
  String? only,
  StringSink out,
) {
  final oracles = [
    for (final testFile in _dartFiles(package, 'test'))
      if (testFile.endsWith('_test.dart'))
        ...scanOwns(
          testFile,
          File(p.join(package, testFile)).readAsStringSync(),
        ),
  ];
  for (final warning in ownsWarnings(oracles)) {
    out.writeln('sibyl_gaps: $warning');
  }
  final owned = ownedRanges(oracles, (path) {
    final file = File(p.join(package, path));
    return file.existsSync() ? file.readAsStringSync() : null;
  }, isDirectory: (path) => Directory(p.join(package, path)).existsSync());
  final plan = _restrict(buildPlan(owned), only);
  if (only == null) return (owned: owned, plan: plan, oracles: oracles);
  final file = plan.targets.single.file;
  final owners = {
    for (final range in owned)
      if (range.file == file) (range.testFile, range.id),
  };
  return (
    owned: owned,
    plan: plan,
    oracles: [
      for (final oracle in oracles)
        if (owners.contains((oracle.testFile, oracle.id))) oracle,
    ],
  );
}

/// Writes `summary.md` and `gaps.json` of [report] to [outPath], and the gap
/// lines to [out].
void _writeReports(
  GapReport report,
  String outPath,
  StringSink out, {
  required String package,
  required String? selection,
}) {
  File(p.join(outPath, 'summary.md'))
      .writeAsStringSync(renderSummary(report, selection: selection));
  File(p.join(outPath, 'gaps.json')).writeAsStringSync(
    renderGapsJson(report, package: package, selection: selection),
  );
  for (final line in renderLines(report)) {
    out.writeln(line);
  }
  out.writeln('sibyl_gaps: reports in $outPath');
}

/// The command that runs test files of the package with [pubspec]:
/// `<dart> test`, or `<flutter root>/bin/flutter test` for a Flutter package.
///
/// The Flutter root is [flutterRootOption], else `FLUTTER_ROOT` of
/// [environment], else the SDK that [dartExecutable] is the Dart of
/// (`<flutter root>/bin/cache/dart-sdk/bin/dart`). Throws a [Refusal] when
/// none is known.
List<String> testCommandFor({
  required String pubspec,
  required String? flutterRootOption,
  required Map<String, String> environment,
  required String dartExecutable,
}) {
  if (!usesFlutter(pubspec)) {
    return [dartExecutable, 'test'];
  }
  final root =
      flutterRootOption ??
      environment['FLUTTER_ROOT'] ??
      _flutterRootOf(dartExecutable);
  if (root == null) {
    throw Refusal(
      'the package uses Flutter, and no Flutter SDK is known: no '
      '--flutter-root, no FLUTTER_ROOT, and $dartExecutable is not the Dart '
      'of a Flutter SDK',
      fix: 'pass --flutter-root <the Flutter SDK directory>',
    );
  }
  return [p.join(root, 'bin', 'flutter'), 'test'];
}

final _flutterSdk = RegExp(r'^\s+sdk:\s*flutter\s*(#.*)?$', multiLine: true);

/// True when [pubspec] has a dependency from the Flutter SDK.
bool usesFlutter(String pubspec) =>
    _flutterSdk.hasMatch(pubspec.replaceAll('\r\n', '\n'));

String? _flutterRootOf(String dartExecutable) {
  final parts = p.split(p.normalize(dartExecutable));
  const tail = ['bin', 'cache', 'dart-sdk', 'bin'];
  if (parts.length <= tail.length + 1 ||
      !const {'dart', 'dart.exe'}.contains(parts.last)) {
    return null;
  }
  final at = parts.length - 1 - tail.length;
  for (final (index, part) in tail.indexed) {
    if (parts[at + index] != part) {
      return null;
    }
  }
  return p.joinAll(parts.take(at));
}

MutantPlan _restrict(MutantPlan plan, String? only) {
  if (only == null) {
    return plan;
  }
  final file = p.posix.normalize(only.replaceAll(r'\', '/'));
  final kept = [
    for (final target in plan.targets)
      if (target.file == file) target,
  ];
  if (kept.isEmpty) {
    throw Refusal(
      '--only $only: no oracle owns $file',
      fix: 'pass one of the owned files: ${plan.files.join(', ')}',
    );
  }
  return MutantPlan(kept);
}

/// The `.dart` files below [dir] of [package], relative to the package with
/// `/`, sorted. Follows links, so linked oracle tests are found.
List<String> _dartFiles(String package, String dir) {
  final root = Directory(p.join(package, dir));
  if (!root.existsSync()) {
    return const [];
  }
  return [
    for (final entity in root.listSync(recursive: true))
      if (entity is File && entity.path.endsWith('.dart'))
        p.posix.joinAll(p.split(p.relative(entity.path, from: package))),
  ]..sort();
}
