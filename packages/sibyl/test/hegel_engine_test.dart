import 'dart:async';
import 'dart:ffi' show Abi;

import 'package:hegeltest/hegeltest.dart';
import 'package:sibyl/hegel.dart';
import 'package:sibyl/runner.dart';
import 'package:sibyl/sibyl.dart';
import 'package:test/test.dart';

import 'support/fixture_runner.dart';

const law = Law(
  statement: 'The echo equals the input.',
  authority: 'test',
  limits: 'none',
);

Verdict echoCheck(int history, List<Observation> observations, int expected) =>
    differs('echo', actual: observations.single.value, expected: expected) ??
    pass;

/// The `history:` line of an `OracleViolation` message.
String historyOf(String message) =>
    RegExp(r'^\s*history: (.*)$', multiLine: true).firstMatch(message)![1]!;

/// A [HistorySource] that only records what `oracleProperty` registered.
final class RecordingSource<H>() implements HistorySource<H> {
  String? name;
  int? seed;
  int? runs;
  FutureOr<void> Function(H history)? body;

  @override
  void registerCampaign({
    required String name,
    required int seed,
    required int runs,
    required FutureOr<void> Function(H history) body,
  }) {
    this.name = name;
    this.seed = seed;
    this.runs = runs;
    this.body = body;
  }
}

void main() {
  group('campaignSeed', () {
    test('honours SIBYL_SEED', () {
      expect(campaignSeed({'SIBYL_SEED': '42'}), 42);
    });

    test('is random and non-negative without SIBYL_SEED', () {
      final seeds = [for (var i = 0; i < 10; i++) campaignSeed({})];
      expect(seeds, everyElement(inInclusiveRange(0, 1 << 32)));
      expect(seeds.toSet().length, greaterThan(1));
    });

    test('treats an empty SIBYL_SEED as unset', () {
      final seeds = [
        for (var i = 0; i < 10; i++) campaignSeed({'SIBYL_SEED': ''}),
      ];
      expect(seeds.toSet().length, greaterThan(1));
    });

    test('rejects a SIBYL_SEED that is not a non-negative integer', () {
      for (final raw in ['x', '-1', '1.5']) {
        expect(
          () => campaignSeed({'SIBYL_SEED': raw}),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('SIBYL_SEED must be a non-negative integer'),
            ),
          ),
        );
      }
    });
  });

  group('hegelUnsupportedReason', () {
    test('is null where hegel bundles a native library', () {
      for (final abi in [
        Abi.macosArm64,
        Abi.linuxX64,
        Abi.linuxArm64,
        Abi.windowsX64,
        Abi.windowsArm64,
      ]) {
        expect(hegelUnsupportedReason(abi), isNull, reason: '$abi');
      }
    });

    test('names the ABI elsewhere', () {
      expect(
        hegelUnsupportedReason(Abi.macosX64),
        'hegel has no native library for macos_x64',
      );
      expect(
        hegelUnsupportedReason(Abi.androidArm64),
        'hegel has no native library for android_arm64',
      );
    });
  });

  group('oracleProperty with a HistorySource', () {
    final source = RecordingSource<int>();
    oracleProperty<int, int>(
      id: 'echo.recorded',
      law: law,
      owns: const [],
      generated: source,
      runs: 7,
      model: (h) => h,
      driver: (h, observe) => observe('echo', h == 3 ? 4 : h),
      check: echoCheck,
    );

    test('registers one campaign named generated, with runs and a seed', () {
      expect(source.name, 'generated');
      expect(source.runs, 7);
      expect(source.seed, inInclusiveRange(0, 1 << 32));
    });

    test('its body judges each history and carries the seed', () async {
      await source.body!(1);
      await expectLater(
        () => source.body!(3),
        throwsA(
          isA<OracleViolation>().having(
            (e) => e.toString(),
            'toString',
            allOf(
              contains("law 'echo.recorded' violated"),
              contains('history: 3'),
              contains('replay: SIBYL_SEED=${source.seed} dart test '),
            ),
          ),
        ),
      );
    });
  });

  group('hegelHistories', () {
    var calls = 0;
    oracleProperty<int, int>(
      id: 'echo.hegel',
      law: law,
      owns: const [],
      generated: hegelHistories(integers(min: 0, max: 1000)),
      runs: 5,
      model: (h) => h,
      driver: (h, observe) {
        calls++;
        observe('echo', h);
      },
      check: echoCheck,
    );

    // The campaign is this group's only test, so the count holds however
    // the tests are ordered or selected.
    tearDownAll(() => expect(calls, inInclusiveRange(1, 5)));
  });

  group('SIBYL_SEED', () {
    Future<List<String>> drawn(String seed) async {
      final tests = await runFixture(
        'test/fixtures/seeded_oracle.dart',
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

  group('stack_generated_oracle fixture', () {
    const name = 'stack.capacity generated';
    late FixtureTest campaign;

    setUpAll(() async {
      final tests = await runFixture(
        'test/fixtures/stack_generated_oracle.dart',
        environment: {'HEGEL_DATABASE': '0'},
      );
      campaign = tests[name]!;
    });

    test('finds the planted bug without examples', () {
      expect(campaign.result, 'failure');
      final message = campaign.errors.single;
      expect(message, contains("OracleViolation: law 'stack.capacity'"));
      expect(
        message,
        contains("expected: ('throws', 'StateError: Bad state: full')"),
      );
    });

    test('shrinks the history to at most 6 operations', () {
      final history = historyOf(campaign.errors.single);
      final ops = RegExp(r"'(push \d|pop)'").allMatches(history).length;
      expect(ops, inInclusiveRange(4, 6), reason: history);
    });

    test('prints the seed and the replay line', () {
      expect(
        campaign.prints.single,
        matches(
          RegExp(
            r"^sibyl: law 'stack.capacity' generated campaign, seed \d+; "
            r'replay: SIBYL_SEED=\d+ dart test '
            "test/fixtures/stack_generated_oracle.dart --plain-name '"
            '$name'
            r"'$",
          ),
        ),
      );
    });

    test('the replay line reproduces with HEGEL_DATABASE=0', () async {
      final message = campaign.errors.single;
      final replay = RegExp(
        r"^\s*replay: SIBYL_SEED=(\d+) dart test (\S+) --plain-name '(.*)'$",
        multiLine: true,
      ).firstMatch(message)!;
      final replayed = await runFixture(
        replay[2]!,
        args: ['--plain-name', replay[3]!],
        environment: {'SIBYL_SEED': replay[1]!, 'HEGEL_DATABASE': '0'},
      );
      expect(replayed.keys, [name]);
      final again = replayed[name]!;
      expect(again.result, 'failure');
      expect(
        again.errors.single,
        allOf(
          contains("OracleViolation: law 'stack.capacity'"),
          contains('replay: SIBYL_SEED=${replay[1]} '),
        ),
      );
      expect(historyOf(again.errors.single), historyOf(message));
    });
  });

  test('an unsupported ABI skips the campaign with a reason', () async {
    final tests = await runFixture('test/fixtures/unsupported_abi_oracle.dart');
    final campaign = tests['echo generated']!;
    expect(campaign.skipped, isTrue);
    expect(campaign.skipReason, 'hegel has no native library for macos_x64');
    expect(tests['echo example: 1']!.result, 'success');
  });
}
