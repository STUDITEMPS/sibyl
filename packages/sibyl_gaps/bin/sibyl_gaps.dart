import 'dart:io';

import 'package:sibyl_gaps/sibyl_gaps.dart';

/// Usage:
///
/// ```sh
/// sibyl_gaps --package <dir> [--only <lib file>] [--out <dir>] [--flutter-root <dir>]
/// ```
///
/// Exit codes: 0 no owned survivors, 1 owned survivors, 2 refused,
/// 3 internal error.
Future<void> main(List<String> args) async {
  exitCode = await gapsMain(args);
}
