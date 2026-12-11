import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:sibyl_lints/src/pure_model.dart';
import 'package:test/test.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(PureModelTest);
  });
}

/// Each banned API: the import it needs and an expression that uses it.
const _banned = {
  'DateTime.now': ('', 'DateTime.now()'),
  'DateTime.timestamp': ('', 'DateTime.timestamp()'),
  'Random': ("import 'dart:math';", 'Random()'),
  'Timer': ("import 'dart:async';", 'Timer(Duration.zero, () {})'),
  'Stopwatch': ('', 'Stopwatch()'),
  'clock.now': ("import 'package:clock/clock.dart';", 'clock.now()'),
};

@reflectiveTest
class PureModelTest() extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = PureModel();
    newPackage('sibyl').addFile('lib/sibyl.dart', '''
void oracleProperty<H, E>({
  required E Function(H history) model,
  required void Function(H history, void Function(String) observe) driver,
  required bool Function(H history, List<Object?> observed, E expected) check,
}) {}
''');
    newPackage('sibyl_flutter').addFile('lib/sibyl_flutter.dart', '''
void oracleWidgetProperty<H, E>({
  required E Function(H history) model,
  required void Function(H history, void Function(String) observe) driver,
  required bool Function(H history, List<Object?> observed, E expected) check,
}) {}
''');
    newPackage('clock').addFile('lib/clock.dart', '''
class Clock {
  const Clock();
  DateTime now() => throw 0;
  DateTime agoBy(Duration duration) => now().subtract(duration);
}
Clock get clock => const Clock();
''');
    super.setUp();
    _addTimestampToMockSdk();
  }

  /// The analyzer's mock SDK declares `DateTime.now` but not
  /// `DateTime.timestamp`; add it next to `now`.
  void _addTimestampToMockSdk() {
    const now = 'DateTime.now() : this._now();';
    final core = sdkRoot.getFolder('lib').getFile('core/core.dart');
    final source = core.readAsStringSync();
    if (!source.contains(now)) {
      throw StateError('The mock SDK no longer declares `$now`.');
    }
    core.writeAsStringSync(
      source.replaceFirst(now, '$now\n  DateTime.timestamp() : this._now();'),
    );
  }

  /// Uses [expression] in `model:`, `driver:` and `check:` of both oracles,
  /// and once outside them. Expects a lint in each `model:` and `check:` only.
  Future<void> _assertFlaggedInModelAndCheckOnly(String api) async {
    final (import, expression) = _banned[api]!;
    final code =
        '''
$import
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';

Object? outside() => $expression;

void main() {
  oracleProperty<int, Object?>(
    model: (h) => $expression,
    driver: (h, observe) => $expression,
    check: (h, o, e) => $expression == e,
  );
  oracleWidgetProperty<int, Object?>(
    model: (h) => $expression,
    driver: (h, observe) => $expression,
    check: (h, o, e) => $expression == e,
  );
}
''';
    final offsets = <int>[];
    for (final marker in ['model: (h) => ', 'check: (h, o, e) => ']) {
      for (
        var at = code.indexOf(marker);
        at != -1;
        at = code.indexOf(marker, at + 1)
      ) {
        offsets.add(at + marker.length);
      }
    }
    offsets.sort();
    expect(offsets, hasLength(4));
    final lints = [
      for (final offset in offsets)
        lint(offset, expression.length, messageContainsAll: ["'$api'"]),
    ];
    await assertDiagnostics(code, lints);
  }

  void test_dateTimeNow() => _assertFlaggedInModelAndCheckOnly('DateTime.now');

  void test_dateTimeTimestamp() =>
      _assertFlaggedInModelAndCheckOnly('DateTime.timestamp');

  void test_random() => _assertFlaggedInModelAndCheckOnly('Random');

  void test_timer() => _assertFlaggedInModelAndCheckOnly('Timer');

  void test_stopwatch() => _assertFlaggedInModelAndCheckOnly('Stopwatch');

  void test_clockNow() => _assertFlaggedInModelAndCheckOnly('clock.now');

  Future<void> test_timerStaticCall_isFlagged() async {
    const code = '''
import 'dart:async';
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<int, void>(
    model: (h) => Timer.run(() {}),
    driver: (h, observe) {},
    check: (h, o, e) => true,
  );
}
''';
    await assertDiagnostics(code, [
      lint(code.indexOf('Timer.run'), 'Timer.run(() {})'.length),
    ]);
  }

  Future<void> test_tearOff_insideBlockBody_isFlagged() async {
    const code = '''
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<int, DateTime Function()>(
    model: (h) {
      if (h > 0) {
        return DateTime.now;
      }
      return DateTime.now;
    },
    driver: (h, observe) {},
    check: (h, o, e) => true,
  );
}
''';
    final first = code.indexOf('DateTime.now');
    await assertDiagnostics(code, [
      lint(first, 12),
      lint(code.indexOf('DateTime.now', first + 1), 12),
    ]);
  }

  Future<void> test_prefixedImports_areResolved() async {
    const code = '''
import 'dart:math' as math;
import 'package:sibyl/sibyl.dart' as d;

void main() {
  d.oracleProperty<int, int>(
    model: (h) => math.Random(h).nextInt(10),
    driver: (h, observe) {},
    check: (h, o, e) => true,
  );
}
''';
    await assertDiagnostics(code, [
      lint(code.indexOf('math.Random'), 'math.Random(h)'.length),
    ]);
  }

  Future<void> test_lookalikeOracle_isClean() async {
    await assertNoDiagnostics('''
void oracleProperty({
  required Object? Function(int h) model,
  required bool Function(int h) check,
}) {}

void main() {
  oracleProperty(
    model: (h) => DateTime.now(),
    check: (h) => DateTime.now().millisecondsSinceEpoch > h,
  );
}
''');
  }

  Future<void> test_lookalikeClass_isClean() async {
    await assertNoDiagnostics('''
import 'package:sibyl/sibyl.dart';

class Random {
  int next() => 4;
}

void main() {
  oracleProperty<int, int>(
    model: (h) => Random().next(),
    driver: (h, observe) {},
    check: (h, o, e) => e == h,
  );
}
''');
  }

  // Known limits: these pin what the rule does not see. If one starts
  // failing, the rule got stronger; update the dartdoc on PureModel.

  Future<void> test_limit_namedFunctionModel_isNotFollowed() async {
    await assertNoDiagnostics('''
import 'package:sibyl/sibyl.dart';

int expectedFor(int h) => DateTime.now().millisecondsSinceEpoch + h;

void main() {
  oracleProperty<int, int>(
    model: expectedFor,
    driver: (h, observe) {},
    check: (h, o, e) => true,
  );
}
''');
  }

  Future<void> test_limit_capturedRandom_isNotFlagged() async {
    const code = '''
import 'dart:math';
import 'package:sibyl/sibyl.dart';

void main() {
  final rng = Random(1);
  oracleProperty<int, int>(
    model: (h) => rng.nextInt(10) + h,
    driver: (h, observe) {},
    check: (h, o, e) => rng.nextBool(),
  );
}
''';
    await assertNoDiagnostics(code);
  }

  Future<void> test_limit_clockAgoBy_isNotFlagged() async {
    await assertNoDiagnostics('''
import 'package:clock/clock.dart';
import 'package:sibyl/sibyl.dart';

void main() {
  oracleProperty<int, DateTime>(
    model: (h) => clock.agoBy(Duration(days: h)),
    driver: (h, observe) {},
    check: (h, o, e) => true,
  );
}
''');
  }
}
