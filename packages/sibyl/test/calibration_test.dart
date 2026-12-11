import 'package:sibyl/sibyl.dart';
import 'package:test/test.dart';

import 'support/fixture_runner.dart';

void main() {
  group('Calibration', () {
    test('needs exactly one of corrupt or driver', () {
      expect(
        () => Calibration<int>(name: 'none', history: 1, difference: 'x'),
        throwsArgumentError,
      );
      expect(
        () => Calibration<int>(
          name: 'both',
          history: 1,
          difference: 'x',
          corrupt: (o) => o,
          driver: (_, _) {},
        ),
        throwsArgumentError,
      );
    });
  });

  group('the four calibration outcomes', () {
    late Map<String, FixtureTest> tests;

    setUpAll(() async {
      tests = await runFixture('test/fixtures/stack_oracle.dart');
    });

    FixtureTest calibration(String name) =>
        tests['stack.capacity calibration: $name']!;

    test('a failing clean history reports a broken premise', () {
      final test = calibration('clean failed');
      expect(test.result, 'failure');
      expect(
        test.errors.single,
        contains(
          "calibration 'clean failed' of law 'stack.capacity': "
          'the clean history failed, so the premise is broken.',
        ),
      );
    });

    test('a check that passes the wrong answer says so', () {
      final test = calibration('check passed');
      expect(test.result, 'failure');
      expect(
        test.errors.single,
        contains('the check passed the wrong answer.'),
      );
    });

    test('a violation at the wrong checkpoint is the wrong reason', () {
      final test = calibration('wrong reason');
      expect(test.result, 'failure');
      final message = test.errors.single;
      expect(
        message,
        contains('the check rejected the wrong answer for the wrong reason.'),
      );
      expect(
        message,
        contains(
          "wanted: checkpoint 'push' and a difference matching "
          "'expected 1, actual 9'",
        ),
      );
      expect(message, contains("got: checkpoint 'pop'"));
    });

    test('a violation with a non-matching difference is the wrong reason', () {
      final test = calibration('wrong difference');
      expect(test.result, 'failure');
      final message = test.errors.single;
      expect(
        message,
        contains('the check rejected the wrong answer for the wrong reason.'),
      );
      expect(
        message,
        contains(
          "wanted: checkpoint 'pop' and a difference matching "
          "'expected 1, actual 7'",
        ),
      );
      expect(
        message,
        contains(r"got: checkpoint 'pop': at .$2: expected 1, actual 2"),
      );
    });

    test('without a checkpoint, a matching difference at any one passes', () {
      final test = calibration('any checkpoint');
      expect(test.result, 'success');
      expect(test.prints.single, contains("the right law fired at 'pop': "));
    });

    test('without a checkpoint, a wrong difference wants any checkpoint', () {
      final test = calibration('any checkpoint, wrong difference');
      expect(test.result, 'failure');
      expect(
        test.errors.single,
        contains(
          'wanted: any checkpoint and a difference matching '
          "'expected 1, actual 7'",
        ),
      );
    });

    test('the right law firing passes and says so', () {
      final test = calibration('right law');
      expect(test.result, 'success');
      expect(test.errors, isEmpty);
      expect(test.prints.single, contains("the right law fired at 'pop': "));
    });

    test('the four messages are distinct', () {
      final messages = [
        for (final name in ['clean failed', 'check passed', 'wrong reason'])
          calibration(name).errors.single,
        calibration('right law').prints.single,
      ];
      expect(messages.toSet(), hasLength(4));
    });
  });
}
