import 'dart:io';

import 'package:sibyl_gaps/sibyl_gaps.dart';
import 'package:sibyl_gaps/src/background.dart';

/// Usage:
///
/// ```sh
/// sibyl_gaps [start] --package <dir> [--only <lib file>] [--no-mutants] [--gaps-of <dir>] [--out <dir>] [--flutter-root <dir>]
/// sibyl_gaps watch --log <path> [--from-line <n>]
/// sibyl_gaps stop --log <path>
/// ```
///
/// Exit codes: 0 no owned survivors, 1 owned survivors, 2 refused,
/// 3 internal error.
Future<void> main(List<String> args) async {
  if (args.length >= 2 && args.first == '_worker') {
    exitCode = await worker(
      args[1],
      (sink) => gapsMain(args.sublist(2), out: sink, err: sink),
    );
  } else {
    exitCode = await gapsMain(args);
  }
}
