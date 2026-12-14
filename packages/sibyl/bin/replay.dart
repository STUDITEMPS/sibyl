import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  if (args
      case [
        final runner && ('dart' || 'flutter'),
        final suite,
        final name,
        ...final seeds,
      ]
      when seeds.isEmpty ||
          (seeds.length == 1 && (int.tryParse(seeds.single) ?? -1) >= 0)) {
    final seed = seeds.isEmpty ? null : int.parse(seeds.single);
    exitCode = await _replay(runner, suite, name, seed);
    return;
  }
  stderr.writeln(
    'Usage: dart run sibyl:replay <dart|flutter> <file> <test name> [seed]',
  );
  exitCode = 64;
}

Future<int> _replay(String runner, String suite, String name, int? seed) async {
  final file = File(suite).absolute;
  if (!file.existsSync()) {
    stderr.writeln('sibyl replay: no test file $suite');
    return 66;
  }
  final flutterRoot = runner == 'flutter' ? _flutterRoot() : null;
  if (runner == 'flutter' && flutterRoot == null) {
    stderr.writeln(
      'sibyl replay: run with the Flutter SDK Dart or set FLUTTER_ROOT',
    );
    return 69;
  }

  final ProcessResult child;
  final flutterTool = flutterRoot == null
      ? null
      : _flutterTool(flutterRoot).path;
  final dart = flutterRoot == null
      ? Platform.resolvedExecutable
      : Directory(flutterRoot).absolute.uri
            .resolve(
              'bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}',
            )
            .toFilePath();
  try {
    child = await Process.run(
      dart,
      [
        ?flutterTool,
        'test',
        '--reporter',
        'json',
        '--name',
        '^${RegExp.escape(name)}\$',
        file.path,
      ],
      environment: {
        'FLUTTER_ROOT': ?flutterRoot,
        if (seed != null) ...{'SIBYL_SEED': '$seed', 'HEGEL_DATABASE': '0'},
      },
    );
  } on ProcessException catch (error) {
    stderr.writeln('sibyl replay: $error');
    return 69;
  }

  final reached = <int>{};
  final campaigns = <int>{};
  final completed = <int, String>{};
  for (final line in LineSplitter.split(child.stdout as String)) {
    final Object? event;
    try {
      event = jsonDecode(line);
    } on FormatException {
      stdout.writeln(line);
      continue;
    }
    switch (event) {
      case {
            'type': 'testStart',
            'test': {'id': final int id, 'name': final String test},
          }
          when test == name:
        reached.add(id);
      case {
        'type': 'print',
        'testID': final int id,
        'message': final String message,
      }:
        stdout.writeln(message);
        if (seed != null &&
            message.startsWith("sibyl: law '") &&
            message.contains(' generated campaign, seed $seed;')) {
          campaigns.add(id);
        }
      case {
        'type': 'error',
        'error': final String error,
        'stackTrace': final String stack,
      }:
        stderr
          ..writeln(error)
          ..writeln(stack);
      case {
        'type': 'testDone',
        'testID': final int id,
        'result': final String result,
        'skipped': false,
        'hidden': false,
      }:
        completed[id] = result;
    }
  }
  stderr.write(child.stderr as String);
  if (reached.length != 1) {
    final why = reached.isEmpty ? 'never ran' : 'matched more than one test';
    stderr.writeln('sibyl replay: $name $why in $suite');
    return 79;
  }
  final id = reached.single;
  if (!completed.containsKey(id) || (seed != null && !campaigns.contains(id))) {
    stderr.writeln(
      'sibyl replay: $name did not complete the requested run in $suite',
    );
    return child.exitCode == 0 ? 79 : child.exitCode;
  }
  if (child.exitCode != 0) return child.exitCode;
  if (completed[id] != 'success') return 1;
  stdout.writeln('sibyl replay: $name passed in $suite');
  return 0;
}

File _flutterTool(String root) => File.fromUri(
  Directory(root).absolute.uri.resolve('bin/cache/flutter_tools.snapshot'),
);

String? _flutterRoot() {
  final dartPath = File(Platform.resolvedExecutable).resolveSymbolicLinksSync();
  final sdk = File(dartPath).parent.parent.parent.parent.parent.path;
  for (final root in [?Platform.environment['FLUTTER_ROOT'], sdk]) {
    if (_flutterTool(root).existsSync()) return root;
  }
  final path = Platform.environment['PATH'] ?? '';
  for (final bin in path.split(Platform.isWindows ? ';' : ':')) {
    final directory = Directory(bin).absolute;
    final launcher = directory.uri.resolve(
      Platform.isWindows ? 'flutter.bat' : 'flutter',
    );
    if (File.fromUri(launcher).existsSync() &&
        _flutterTool(directory.parent.path).existsSync()) {
      return directory.parent.path;
    }
  }
  return null;
}
