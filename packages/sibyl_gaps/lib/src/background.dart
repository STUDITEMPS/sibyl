import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:sibyl_gaps/src/errors.dart';

/// Reuse the caller's package resolution, including when sibyl_gaps is
/// a dev dependency of another package.
Future<int> startCheck(List<String> args, StringSink out) async {
  final dir = Directory.systemTemp.createTempSync('sibyl_gaps_run_');
  final log = p.join(dir.path, 'run.log');
  final config = await Isolate.packageConfig;
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:sibyl_gaps/sibyl_gaps.dart'),
  );
  final child = await Process.start(Platform.resolvedExecutable, [
    if (config != null) '--packages=$config',
    library!.resolve('../bin/sibyl_gaps.dart').toFilePath(),
    '_worker',
    log,
    ...args,
  ], mode: ProcessStartMode.detached);
  final ready = File('$log.pid');
  final timer = Stopwatch()..start();
  while (!ready.existsSync()) {
    if (timer.elapsed > const Duration(seconds: 30)) {
      File('$log.stop').createSync();
      throw Refusal(
        'worker failed to start for $log',
        fix: 'run the check in the foreground',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  out.writeln('sibyl_gaps: started pid=${child.pid} log=$log');
  return 0;
}

/// Only the worker signals its own process group. A copied or stale log
/// cannot send a signal to an unrelated process with a recycled pid.
Future<int> worker(String log, Future<int> Function(StringSink) run) async {
  // The driver appends provisional gaps while it runs. Append the final
  // report afterwards so the writers never share a file offset.
  final file = File(log)..createSync(exclusive: true);
  final sink = StringBuffer();
  final lock = File('$log.lock').openSync(mode: FileMode.append)..lockSync();
  final stop = File('$log.stop');
  final signals = Platform.isWindows
      ? null
      : ProcessSignal.sigterm.watch().listen((_) => stop.createSync());
  try {
    final marker = File('$log.pid.tmp')..createSync(exclusive: true);
    try {
      marker
        ..writeAsStringSync('$pid')
        ..renameSync('$log.pid');
    } on FileSystemException {
      try {
        marker.deleteSync();
      } on FileSystemException {
        // Keep the original write or rename error.
      }
      rethrow;
    }
    final code = stop.existsSync()
        ? 130
        : await runZoned(
            () => run(sink),
            zoneValues: {_stopRequest: stop, _log: log},
          );
    sink.writeln('sibyl_gaps: done exit=$code');
    return code;
  } finally {
    await signals?.cancel();
    file.writeAsStringSync(sink.toString(), mode: FileMode.append);
    lock.closeSync();
  }
}

final _stopRequest = Object();
final _log = Object();
String? get backgroundLog => Zone.current[_log] as String?;

/// Check for cancellation while a test runner is active. The engine still
/// waits for the runner, drains its output and restores its backups.
Future<int> runnerExit(Process process) async {
  final stop = Zone.current[_stopRequest] as File?;
  if (stop == null) return await process.exitCode;
  final timer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
    if (!stop.existsSync()) return;
    timer.cancel();
    if (Platform.isWindows) {
      Process.runSync('taskkill', ['/PID', '${process.pid}', '/T', '/F']);
    } else {
      // A detached Dart process is the leader of its own process group.
      Process.killPid(-pid);
      // dart test can catch SIGTERM while a blocking test holds it up.
      // End that runner too. The worker must stay alive to restore files.
      process.kill(ProcessSignal.sigkill);
    }
  });
  try {
    return await process.exitCode;
  } finally {
    timer.cancel();
  }
}

void checkStopped() {
  if ((Zone.current[_stopRequest] as File?)?.existsSync() ?? false) {
    throw const Stopped();
  }
}

final class const Stopped() implements Exception;

Future<int> controlCheck(
  String command,
  List<String> args,
  StringSink out,
) async {
  final parser = ArgParser()
    ..addOption('log')
    ..addOption('pid');
  if (command == 'watch') parser.addOption('from-line');
  final parsed = parser.parse(args);
  final log = parsed.option('log');
  if (log == null ||
      log.isEmpty ||
      log.startsWith('--') ||
      parsed.rest.isNotEmpty ||
      !File(log).existsSync() ||
      !File('$log.pid').existsSync() ||
      !File('$log.lock').existsSync()) {
    throw const FormatException('give --log <path> printed by start');
  }
  final expected = File('$log.pid').readAsStringSync();
  if (parsed.option('pid') != null && parsed.option('pid') != expected) {
    throw const FormatException('--pid does not match the run named by --log');
  }
  if (command == 'stop') {
    if (!_running(log)) {
      out.writeln('sibyl_gaps: already ended');
      return 0;
    }
    File('$log.stop').createSync();
    final timer = Stopwatch()..start();
    while (_running(log)) {
      if (timer.elapsed > const Duration(seconds: 30)) {
        throw Refusal(
          'still running: $log',
          fix: 'check the log before editing owned code',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    out.writeln('sibyl_gaps: ended pid=$expected');
    return 0;
  }
  final cursor = File('$log.cursor');
  final from =
      parsed.option('from-line') ??
      (cursor.existsSync() ? cursor.readAsStringSync() : '1');
  final first = int.tryParse(from, radix: 10);
  if (first == null || first < 1) {
    throw const FormatException('--from-line must be a positive line number');
  }
  while (true) {
    // Test liveness first so an exit always gets one final read. Do not
    // advance past a trailing partial line.
    final running = _running(log);
    final bytes = File(log).readAsBytesSync();
    final rows = utf8.decode(bytes, allowMalformed: true).split('\n')
      ..removeLast();
    var found = false;
    for (var i = first - 1; i < rows.length; i++) {
      if (_actionable.hasMatch(rows[i])) {
        out.writeln('${i + 1}: ${rows[i]}');
        found = true;
      }
    }
    if (found) {
      cursor.writeAsStringSync('${rows.length + 1}');
      return 0;
    }
    if (!running) {
      if (rows.any((line) => line.startsWith('sibyl_gaps: done '))) {
        out.writeln('sibyl_gaps: no new events');
        return 0;
      }
      out.writeln('sibyl_gaps: exited without done');
      return 1;
    }
    // A missed file notification or a crash cannot strand the watcher.
    try {
      await File(log).parent
          .watch()
          .take(1)
          .timeout(
            const Duration(seconds: 1),
            onTimeout: (sink) => sink.close(),
          )
          .drain<void>();
    } on FileSystemException {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}

final _actionable = RegExp(
  '^sibyl_gaps: (provisional gap |refused:|internal error:|done )',
);

/// The OS releases this lock even when a worker dies before writing done.
bool _running(String log) {
  final lock = File('$log.lock').openSync();
  try {
    lock.lockSync(FileLock.shared);
    return false;
  } on FileSystemException {
    return true;
  } finally {
    lock.closeSync();
  }
}
