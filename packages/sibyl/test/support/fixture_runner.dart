import 'dart:convert';
import 'dart:io';

/// The outcome of one test inside a fixture run.
final class FixtureTest(final String name) {
  String? result;
  bool skipped = false;
  String? skipReason;
  final List<String> errors = [];
  final List<String> prints = [];
}

/// Runs `<executable> test <fixturePath> --reporter json` from the package
/// directory (plus [args], with [environment] added to the process
/// environment) and returns each visible test by its full name.
///
/// [executable] defaults to the `dart` running this test; sibyl_flutter's
/// meta tests pass `flutter`. This file is shared by both packages' tests.
Future<Map<String, FixtureTest>> runFixture(
  String fixturePath, {
  String? executable,
  List<String> args = const [],
  Map<String, String>? environment,
}) async {
  final process = await Process.run(executable ?? Platform.resolvedExecutable, [
    'test',
    fixturePath,
    ...args,
    '--reporter',
    'json',
  ], environment: environment);
  final byId = <int, FixtureTest>{};
  for (final line in LineSplitter.split(process.stdout as String)) {
    if (!line.startsWith('{')) continue;
    final event = jsonDecode(line) as Map<String, Object?>;
    switch (event['type']) {
      case 'testStart':
        final test = event['test']! as Map<String, Object?>;
        final metadata = test['metadata']! as Map<String, Object?>;
        byId[test['id']! as int] = FixtureTest(test['name']! as String)
          ..skipReason = metadata['skipReason'] as String?;
      case 'error':
        byId[event['testID']! as int]?.errors.add(event['error']! as String);
      case 'print':
        byId[event['testID']! as int]?.prints.add(event['message']! as String);
      case 'testDone':
        if (event['hidden'] == true) {
          byId.remove(event['testID']);
          continue;
        }
        byId[event['testID']! as int]
          ?..result = event['result']! as String
          ..skipped = event['skipped']! as bool;
    }
  }
  if (byId.isEmpty) {
    throw StateError(
      'No tests ran in $fixturePath:\n${process.stdout}\n${process.stderr}',
    );
  }
  return {for (final test in byId.values) test.name: test};
}
