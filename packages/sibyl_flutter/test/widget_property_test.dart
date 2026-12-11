import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sibyl/sibyl.dart';
import 'package:sibyl_flutter/sibyl_flutter.dart';

import 'fixtures/stepper_oracle.dart' as stepper;
import 'support/fixture_runner.dart';

/// The `history:` line of an `OracleViolation` message.
String historyOf(String message) =>
    RegExp(r'^\s*history: (.*)$', multiLine: true).firstMatch(message)![1]!;

/// The exception that `testWidgets` printed for [test].
String violationOf(FixtureTest test) => test.prints.singleWhere(
  (p) => p.contains('EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK'),
);

/// A widget whose build throws.
final class const Broken({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => throw StateError('boom');
}

void main() {
  group('oracleWidgetProperty in process', () {
    // Driver runs per unit, keyed by the unit's test description.
    final runs = <String, int>{};
    oracleWidgetProperty<stepper.Taps, List<int>>(
      id: 'stepper.passing',
      law: const Law(statement: 'clamped', authority: 'test', limits: 'none'),
      owns: const [],
      // Without the planted bug's history, so every unit passes.
      examples: const [
        ['+', '+', '-'],
      ],
      generated: lists(sampled(['-']), maxSize: 5),
      runs: 5,
      model: stepper.model,
      driver: (tester, taps, observe) {
        runs.update(tester.testDescription, (n) => n + 1, ifAbsent: () => 1);
        return stepper.driver(tester, taps, observe);
      },
      check: stepper.check,
      calibrations: [
        Calibration(
          name: 'a fake driver',
          history: const ['+'],
          difference: 'expected 1, actual 0',
          driver: (taps, observe) => observe('count', 0),
        ),
      ],
    );

    // Each unit that ran is checked against its own count, so this holds
    // however the tests are ordered or selected.
    tearDownAll(() {
      final expected = {
        "example: ['+', '+', '-']": equals(1),
        'determinism': equals(2),
        'generated': inInclusiveRange(1, 5),
        'calibration: a fake driver': equals(1),
      };
      for (final MapEntry(key: unit, value: count) in runs.entries) {
        expect(expected, contains(unit));
        expect(count, expected[unit], reason: unit);
      }
    });

    oracleWidgetProperty<int, String>(
      id: 'broken.build',
      law: const Law(statement: 'throws', authority: 'test', limits: 'none'),
      owns: const [],
      examples: const [0],
      model: (h) => 'StateError: Bad state: boom',
      driver: (tester, h, observe) => tester.pumpWidget(const Broken()),
      check: (h, observations, expected) =>
          differs(
            'throws',
            actual: [for (final o in observations) (o.checkpoint, o.value)],
            expected: [('throws', expected)],
          ) ??
          pass,
    );

    oracleWidgetProperty<int, List<String>>(
      id: 'broken.build.then.driver.throw',
      law: const Law(statement: 'throws', authority: 'test', limits: 'none'),
      owns: const [],
      examples: const [0],
      model: (h) => [
        'StateError: Bad state: boom',
        'ArgumentError: Invalid argument(s): driver',
      ],
      driver: (tester, h, observe) async {
        await tester.pumpWidget(const Broken());
        throw ArgumentError('driver');
      },
      check: (h, observations, expected) =>
          differs(
            'throws',
            actual: [for (final o in observations) (o.checkpoint, o.value)],
            expected: [for (final e in expected) ('throws', e)],
          ) ??
          pass,
    );
  });

  group('SIBYL_SEED', () {
    Future<List<String>> drawn(String seed) async {
      final tests = await runFixture(
        'test/fixtures/seeded_widget_oracle.dart',
        environment: {'SIBYL_SEED': seed, 'HEGEL_DATABASE': '0'},
      );
      final campaign = tests['seeded generated']!;
      expect(campaign.result, 'success');
      return [
        for (final p in campaign.prints)
          if (p.startsWith('history: ')) p,
      ];
    }

    test('draws the same histories for the same seed, others for another '
        'seed', () async {
      final first = await drawn('1');
      expect(first, hasLength(greaterThan(1)));
      expect(await drawn('1'), first);
      expect(await drawn('2'), isNot(first));
    });
  });

  group('stepper_oracle fixture', () {
    const campaignName = 'stepper.clamp generated';
    late Map<String, FixtureTest> tests;
    late FixtureTest campaign;

    setUpAll(() async {
      // A fixed seed: a random one missed the planted bug once on a CI
      // runner, and these tests are about what a finding campaign reports.
      tests = await runFixture(
        'test/fixtures/stepper_oracle.dart',
        environment: {'HEGEL_DATABASE': '0', 'SIBYL_SEED': '1'},
      );
      campaign = tests[campaignName]!;
    });

    test('runs examples, determinism and the calibration in testWidgets', () {
      for (final name in [
        'stepper.clamp example: ++-',
        'stepper.clamp example: -+',
        'stepper.clamp determinism',
        'stepper.clamp calibration: an off-by-one count',
      ]) {
        expect(tests[name]?.result, 'success', reason: name);
      }
      expect(tests['stepper.clamp calibration: an off-by-one count']!.prints, [
        "calibration 'an off-by-one count' of law 'stepper.clamp': the right law fired at 'count': at [0].\$2: expected 1, actual 2",
      ]);
    });

    test('the generated campaign finds the planted bug', () {
      // testWidgets reports "Test failed. See exception logs above." and
      // prints the exception itself.
      expect(campaign.result, 'error');
      expect(
        violationOf(campaign),
        allOf(
          contains(
            "OracleViolation: law 'stepper.clamp' violated at "
            "checkpoint 'count'",
          ),
          contains(r'$2: expected 9, actual 10'),
        ),
      );
    });

    test('shrinks the history to ten taps on +', () {
      final history = historyOf(violationOf(campaign));
      expect(history, isNot(contains("'-'")));
      final taps = RegExp(r"'\+'").allMatches(history).length;
      expect(taps, inInclusiveRange(10, 12), reason: history);
    });

    test('prints a flutter test replay line naming the fixture', () {
      expect(
        campaign.prints.first,
        matches(
          RegExp(
            r"^sibyl: law 'stepper.clamp' generated campaign, seed \d+; "
            r'replay: SIBYL_SEED=\d+ flutter test '
            "test/fixtures/stepper_oracle.dart --plain-name '"
            '$campaignName'
            r"'$",
          ),
        ),
      );
      // The violation carries the same line; flutter_test wraps it at 100
      // columns.
      final seed = RegExp(r'seed (\d+);').firstMatch(campaign.prints.first)![1];
      expect(
        violationOf(campaign).replaceAll('\n', ' '),
        contains('replay: SIBYL_SEED=$seed flutter test '),
      );
    });

    test('the replay line reproduces with HEGEL_DATABASE=0', () async {
      final replay = RegExp(
        r"replay: SIBYL_SEED=(\d+) flutter test (\S+) --plain-name '(.*)'$",
      ).firstMatch(campaign.prints.first)!;
      final replayed = await runFixture(
        replay[2]!,
        args: ['--plain-name', replay[3]!],
        environment: {'SIBYL_SEED': replay[1]!, 'HEGEL_DATABASE': '0'},
      );
      expect(replayed.keys, [campaignName]);
      final again = replayed[campaignName]!;
      expect(again.result, 'error');
      expect(historyOf(violationOf(again)), historyOf(violationOf(campaign)));
    });
  });

  test('an unsupported ABI skips the campaign with a reason', () async {
    final tests = await runFixture(
      'test/fixtures/unsupported_abi_widget_oracle.dart',
    );
    final campaign = tests['echo generated']!;
    expect(campaign.skipped, isTrue);
    expect(campaign.skipReason, 'hegel has no native library for macos_x64');
    expect(tests['echo example: 1']!.result, 'success');
  });
}
