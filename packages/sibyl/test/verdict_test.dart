import 'package:sibyl/sibyl.dart';
import 'package:test/test.dart';

String? difference(Object? actual, Object? expected) =>
    differs('cp', actual: actual, expected: expected)?.difference;

void main() {
  group('differs', () {
    test('returns null for deeply equal values', () {
      expect(differs('cp', actual: null, expected: null), isNull);
      expect(difference(true, true), isNull);
      expect(difference('a', 'a'), isNull);
      expect(difference(1, 1), isNull);
      expect(
        difference(
          {
            'a': [
              1,
              {2, 3},
              (4, [5]),
            ],
          },
          {
            'a': [
              1,
              {3, 2},
              (4, [5]),
            ],
          },
        ),
        isNull,
      );
    });

    test('compares nested lists element by element', () {
      expect(
        difference(
          [
            [1, 2],
            [3],
          ],
          [
            [1, 2],
            [4],
          ],
        ),
        'at [1][0]: expected 4, actual 3',
      );
      expect(
        difference([1, 2], [1, 2, 3]),
        'expected length 3, actual length 2',
      );
    });

    test('compares maps by key, then by value', () {
      expect(
        difference(
          {
            'a': {'b': 1},
          },
          {
            'a': {'b': 2},
          },
        ),
        "at ['a']['b']: expected 2, actual 1",
      );
      expect(difference({'a': 1}, {'a': 1, 'b': 2}), "missing key 'b'");
      expect(difference({'a': 1, 'c': 3}, {'a': 1}), "unexpected key 'c'");
      expect(
        difference(
          {
            [1]: 2,
          },
          {
            [1]: 2,
          },
        ),
        'missing key [1]',
        reason: 'keys are looked up with ==',
      );
    });

    test('compares sets by deep membership, ignoring order', () {
      expect(
        difference(
          {
            [1],
            [2],
          },
          {
            [2],
            [1],
          },
        ),
        isNull,
      );
      expect(difference({1, 2}, {1, 3}), 'missing element 3');
      expect(difference({1, 2, 3}, {1, 2}), 'unexpected element 3');
    });

    test('compares positional records field by field', () {
      expect(
        difference(('a', [1, 2]), ('a', [1, 3])),
        r'at .$2[1]: expected 3, actual 2',
      );
      expect(difference((1, 2), (1,)), 'expected (1,), actual (1, 2)');
      expect(
        difference((x: [1]), (x: [1])),
        '(x: [1]) prints the same as expected but is not ==: a record with '
        'named fields is compared with ==, which compares the lists, maps and '
        'sets in it by identity; use a positional record or a map',
        reason: 'named fields fall back to ==',
      );
      expect(difference((x: 1), (x: 1)), isNull);
      expect(
        difference([_Box(1)], [_Box(1)]),
        "at [0]: Box prints the same as expected but is not ==: their type "
        '_Box has no deep == (compare its fields, or a list or record of them)',
      );
    });

    test('treats NaN as equal to NaN, at any depth', () {
      expect(difference(double.nan, double.nan), isNull);
      expect(difference([double.nan], [double.nan]), isNull);
      expect(difference((double.nan,), (double.nan,)), isNull);
      expect(difference(double.nan, 0.0), isNotNull);
    });

    test('tells -0.0 from 0.0, at any depth', () {
      expect(difference(-0.0, 0.0), 'expected 0.0, actual -0.0');
      expect(difference({'x': -0.0}, {'x': 0.0}), isNotNull);
      expect(difference((0.0,), (-0.0,)), isNotNull);
      expect(difference(-0.0, -0.0), isNull);
    });

    test('quotes strings so 1 and "1" read differently', () {
      expect(difference('1', 1), "expected 1, actual '1'");
    });

    test('carries checkpoint, actual and expected on the violation', () {
      final violation = differs('pop', actual: 2, expected: 1)!;
      expect(violation.checkpoint, 'pop');
      expect(violation.actual, 2);
      expect(violation.expected, 1);
      expect(violation.toString(), "Violation at 'pop': expected 1, actual 2");
    });
  });

  test('differs(...) ?? pass yields Pass when equal', () {
    expect(differs('cp', actual: [1], expected: [1]) ?? pass, isA<Pass>());
  });
}

class _Box(final int value) {
  @override
  String toString() => 'Box';
}
