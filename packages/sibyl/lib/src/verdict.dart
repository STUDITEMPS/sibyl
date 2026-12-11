import 'package:sibyl/src/show.dart';

/// The outcome of a check: [Pass] or [Violation].
sealed class const Verdict();

/// The observations agree with the model.
final class const Pass() extends Verdict {
  @override
  String toString() => 'Pass';
}

/// The observations disagree with the model at [checkpoint].
final class const Violation(
  final String checkpoint,

  /// What differs, in words.
  final String difference, {
  final Object? actual,
  final Object? expected,
}) extends Verdict {
  @override
  String toString() => "Violation at '$checkpoint': $difference";
}

/// The passing verdict.
const pass = Pass();

/// A [Violation] at [checkpoint] when [actual] and [expected] are not deeply
/// equal, otherwise null. Use it as `differs(...) ?? pass`.
///
/// Deep equality covers `List`, `Map`, `Set` and records with up to eight
/// positional fields, at any depth, except map keys: those are looked up
/// with `==`, so `{[1]: 2}` differs from another `{[1]: 2}`. A record with
/// named fields is compared with `==` too, so `(a: [1])` differs from
/// another `(a: [1])`; the difference then says so. Numbers follow
/// `identical` semantics for the awkward cases: `NaN` equals `NaN`, and
/// `-0.0` differs from `0.0`. Everything else uses `==`.
Violation? differs(
  String checkpoint, {
  required Object? actual,
  required Object? expected,
}) {
  final difference = firstDifference(actual, expected);
  if (difference == null) return null;
  return Violation(checkpoint, difference, actual: actual, expected: expected);
}

/// Describes the first place where [actual] and [expected] differ, or returns
/// null when they are deeply equal (see [differs]).
String? firstDifference(Object? actual, Object? expected) =>
    _diff(actual, expected, '');

String? _diff(Object? actual, Object? expected, String path) {
  String at(String what) => path.isEmpty ? what : 'at $path: $what';
  final plain = at('expected ${show(expected)}, actual ${show(actual)}');

  if (actual is num && expected is num) {
    return _sameNum(actual, expected) ? null : plain;
  }
  final actualFields = positionalFields(actual);
  final expectedFields = positionalFields(expected);
  if (actualFields != null &&
      expectedFields != null &&
      actualFields.length == expectedFields.length) {
    for (var i = 0; i < expectedFields.length; i++) {
      final d = _diff(actualFields[i], expectedFields[i], '$path.\$${i + 1}');
      if (d != null) return d;
    }
    return null;
  }
  if (actual is List<Object?> && expected is List<Object?>) {
    final common = actual.length < expected.length
        ? actual.length
        : expected.length;
    for (var i = 0; i < common; i++) {
      final d = _diff(actual[i], expected[i], '$path[$i]');
      if (d != null) return d;
    }
    if (actual.length == expected.length) return null;
    return at(
      'expected length ${expected.length}, actual length ${actual.length}',
    );
  }
  if (actual is Map<Object?, Object?> && expected is Map<Object?, Object?>) {
    for (final key in expected.keys) {
      if (!actual.containsKey(key)) return at('missing key ${show(key)}');
      final d = _diff(actual[key], expected[key], '$path[${show(key)}]');
      if (d != null) return d;
    }
    for (final key in actual.keys) {
      if (!expected.containsKey(key)) return at('unexpected key ${show(key)}');
    }
    return null;
  }
  if (actual is Set<Object?> && expected is Set<Object?>) {
    final unmatched = actual.toList();
    for (final element in expected) {
      final index = unmatched.indexWhere((a) => _diff(a, element, '') == null);
      if (index < 0) return at('missing element ${show(element)}');
      unmatched.removeAt(index);
    }
    if (unmatched.isNotEmpty) {
      return at('unexpected element ${show(unmatched.first)}');
    }
    return null;
  }
  if (actual == expected) return null;
  if (show(actual) != show(expected)) return plain;
  // Equal when printed, but not `==`: say why, or the two sides of the
  // message read the same.
  final why = actual is Record
      ? 'a record with named fields is compared with ==, which compares the '
            'lists, maps and sets in it by identity; use a positional record '
            'or a map'
      : 'their type ${actual.runtimeType} has no deep == (compare its fields, '
            'or a list or record of them)';
  return at('${show(actual)} prints the same as expected but is not ==: $why');
}

bool _sameNum(num a, num b) =>
    (a.isNaN && b.isNaN) || (a == b && a.isNegative == b.isNegative);
