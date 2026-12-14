import 'dart:io';

// The meta-test runner shared with sibyl's tests, reached by path because
// it is test support, not sibyl API.
import '../../../sibyl/test/support/fixture_runner.dart' as shared;

export '../../../sibyl/test/support/fixture_runner.dart'
    show FixtureTest, runReplay;

/// Runs `flutter test <fixturePath> --reporter json`; see [shared.runFixture].
Future<Map<String, shared.FixtureTest>> runFixture(
  String fixturePath, {
  List<String> args = const [],
  Map<String, String>? environment,
}) => shared.runFixture(
  fixturePath,
  executable: _flutter,
  args: args,
  environment: environment,
);

/// The `flutter` tool that runs this test. Under `flutter test`,
/// `Platform.resolvedExecutable` is `flutter_tester`, but the tool exports
/// `FLUTTER_ROOT` to the tests it runs (fvm included).
final String _flutter = () {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    throw StateError('FLUTTER_ROOT is not set; run this under flutter test.');
  }
  return '$root/bin/flutter';
}();
