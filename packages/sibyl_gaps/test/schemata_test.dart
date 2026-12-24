import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:path/path.dart' as p;
import 'package:sibyl_gaps/src/schemata.dart';
import 'package:test/test.dart';

const _shipping = 'test/fixtures/gaps_package/lib/shipping.dart.tmpl';

/// Every shape of body the schemata rewrite: block and expression bodies,
/// values and `void`, a getter, a setter, a constructor, `async`, `sync*`,
/// a method of a generic class, and code outside any body. `observe()`
/// gives what the code computes.
const _shapes = r'''
import 'dart:math' as math;

const limit = 3;
final initial = limit + 1;

int fee(int total) {
  if (total >= 5000) {
    return 0;
  }
  return 499;
}

// These conditions must remain visible to Dart's flow and constant analysis.
int always() { if ((true)) return 1; }

int lengthOf(Object x) {
  final valid = x is String;
  if (valid) return x.length;
  return -1;
}

int defaultValue() {
  int inner([int value = 2 > 1 ? 1 : 0]) => value;
  return inner();
}

int twice(int x) => x * 2;

void note(List<int> log, int x) => log.add(x + 1);

String? label(int x) {
  if (x > 2) return 'big';
  return null;
}

Future<int> later(int x) async {
  await Future<void>.delayed(Duration.zero);
  return x - 1;
}

Iterable<int> upTo(int n) sync* {
  for (var i = 0; i < n; i++) {
    yield i;
  }
}

int smaller(int a, int b) => math.min(a, b);

bool notAfter(DateTime a, DateTime b) =>
    a.isBefore(b) || a.isAtSameMomentAs(b);

bool sooner(DateTime? a, DateTime b) => a?.isBefore(b) ?? false;

DateTime tomorrow(DateTime t) => DateTime(t.year, t.month, t.day + 1,
    t.hour, t.minute, t.second, t.millisecond, t.microsecond);

int byTime(DateTime a, DateTime b) => a.compareTo(b);

bool inUtc(DateTime t) => t.toUtc().isUtc;

class Box<T> {
  Box(this.items, int extra) {
    count = items.length + extra;
  }

  final List<T> items;
  int count = 0;
  int _size = 0;

  T get head => items.first;

  set size(int value) => _size = value * 2;

  int get size => _size;

  List<T> both(T other) {
    return [...items, other];
  }
}

int bits(int a, int b) {
  var x = (a & b) + (a | b) * 3 + (a ^ b) * 5 + (a << 2) + (b >> 1) +
      (a >>> 1) + ~b + (a & b ^ a);
  x &= 255;
  x |= 1;
  x ^= 6;
  x <<= 1;
  x >>= 2;
  x >>>= 1;
  return x;
}

bool gate(bool a, bool b, int? n) => a && b || n != null && n > 2;

Object rank(Object o) => switch (o) {
  int(isEven: true) => 'even',
  int n when n > 9 => n * 2,
  int() => 'odd',
  _ => 'other',
};

String kind(Object? o, int? m) {
  final out = StringBuffer();
  switch (o) {
    case int():
      out.write('int');
      break;
    case String() when m != null:
      out.write(m + 1);
    case String() when o.length > 2:
      out.write('long');
    default:
      out.write('?');
  }
  return out.toString();
}

List<int> walk(List<int> xs) {
  final out = <int>[];
  for (final x in xs) {
    if (x < 0) break;
    if (x.isOdd) continue;
    out.add(x);
  }
  var i = 0;
  while (i < xs.length) {
    i++;
    if (xs[i - 1] == 4) continue;
    if (xs[i - 1] == 8) break;
    out.add(-i);
  }
  return out;
}

int size(List<int> xs) => xs.length;

double ratio(int a, int b) => a / b;

String name(Object o) => o.toString();

List<int> evens(List<int> xs) => xs.where((x) => x.isEven).toList();

Iterable<int> tail(List<int> xs) => xs.skip(1);

Set<int> uniq(List<int> xs) => xs.toSet();

Map<String, int> lengths(List<String> xs) =>
    Map.fromIterables(xs, xs.map((x) => x.length));

Future<bool> busy(List<int> xs) async => xs.any((x) => x > 3);

String guarded(int x) {
  try {
    if (x < 0) throw ArgumentError('negative');
    try {
      if (x > 9) throw StateError('big');
    } on StateError {
      x = 9;
      rethrow;
    }
    return 'ok $x';
  } on Error catch (e) {
    return '${e.runtimeType} $x';
  }
}

List<int> built(int x, List<int>? more) {
  final out = <int>[]..add(x)..add(x + 1);
  out..add(2)..addAll([...out, ...?more, 7]);
  more?..add(5)..add(6);
  return out;
}

List<Object> bags(List<int> xs) =>
    [<int>{...xs, 1}.toList(), {'k': xs.length}, {...xs, 0}.length];

int memo(Map<String, int> cache, int x) {
  cache['k'] ??= x;
  return cache['k']! + x;
}

// Inputs outside every body: no mutants of their own to run.
const _ints = [2, 3, 4, -1, 6, 8, 11, 1, 12];
const _pairs = [(5, 3), (12, 7), (-1, 1)];
const _gates = [
  (true, true, null), (true, false, 3), (false, true, 1), (false, false, 5),
];
const _kinds = [(1, null), ('a', 2), ('abc', null), ('a', null)];

DateTime _t(int s) => DateTime.utc(2026, 1, 1, 0, 0, s);

Future<String> observe() async {
  final log = <int>[];
  note(log, 4);
  final box = Box<int>([7, 8], 1)..size = 5;
  return jsonEncode([
    always(), lengthOf('ok'), lengthOf(1), defaultValue(),
    fee(4999), fee(5000), twice(3), log, label(1), label(3),
    await later(5), upTo(3).toList(), smaller(2, 9), initial,
    box.count, box.head, box.size, box.both(9),
    for (final (x, y) in [(1, 2), (2, 2), (3, 2)])
      [notAfter(_t(x), _t(y)), sooner(_t(x), _t(y))],
    sooner(null, _t(1)),
    tomorrow(DateTime(2026, 3, 28, 12, 30, 15, 7, 9)).toIso8601String(),
    byTime(_t(1), _t(2)),
    inUtc(DateTime(2026)),
    for (final (a, b) in _pairs)
      [bits(a, b), ratio(a, b), guarded(a), memo({}, a), memo({'k': b}, a)],
    for (final (a, b, n) in _gates) gate(a, b, n),
    for (final o in [..._ints, 'x']) rank(o),
    for (final (o, m) in _kinds) kind(o, m),
    walk(_ints), size(_ints), name(_ints), evens(_ints),
    tail(_ints).toList(), uniq(_ints).toList(), await busy(_ints),
    lengths([for (final (o, _) in _kinds) '$o']),
    built(_ints.first, _ints), built(_ints.last, null), bags(_ints),
  ]);
}
''';

/// What makes a program of [_shapes] runnable by [Isolate.spawnUri]: each
/// argument sets the switch (when [setSwitch]) and runs `observe()` once.
String _harness({required bool setSwitch}) =>
    '\n'
    'Future<void> main(List<String> args, SendPort port) async {\n'
    '  final out = <String>[];\n'
    '  for (final arg in args) {\n'
    '    ${setSwitch ? '$mutantSwitch = int.parse(arg);' : ''}\n'
    '    try {\n'
    '      out.add(await observe());\n'
    '    } on Object catch (e) {\n'
    r"      out.add('throws ${e.runtimeType}');"
    '\n'
    '    }\n'
    '  }\n'
    '  port.send(out);\n'
    '}\n';

/// [text] with the arguments [a] and [b] swapped.
String _swap(String text, String a, String b) =>
    text.replaceFirst('$a, $b', '\u0000').replaceFirst('\u0000', '$b, $a');

const _header = "import 'dart:convert';\nimport 'dart:isolate';\n";

/// The results of [tasks], run a few at a time: each mutant's run then
/// gets its time limit to itself, not shared with hundreds of others.
Future<List<T>> _pooled<T>(List<Future<T> Function()> tasks) async {
  final results = List<T?>.filled(tasks.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < tasks.length) {
      final index = next++;
      results[index] = await tasks[index]();
    }
  }

  await Future.wait([
    for (var i = 0; i < Platform.numberOfProcessors; i++) worker(),
  ]);
  return results.cast<T>();
}

void main() {
  test('the mutants of the fixture are those dart_mutant 0.2.2 made', () {
    final source = File(_shipping).readAsStringSync();
    final expected = jsonDecode(
      File('test/fixtures/gaps_package/expected_mutants.json')
          .readAsStringSync(),
    ) as List<Object?>;
    expect([
      for (final mutant in fileMutants(source, keep: (_) => true))
        {
          'file': 'lib/shipping.dart',
          'line': mutant.line,
          'column': mutant.column,
          'mutatorName': mutant.mutator,
          'replacement': mutant.replacement,
          'original': source.substring(mutant.offset, mutant.end),
        },
    ], expected);
  });

  test('keep limits the mutants to lines, and ids start at firstId', () {
    final source = File(_shipping).readAsStringSync();
    final mutants = fileMutants(source, keep: (line) => line == 8, firstId: 7);
    expect([for (final m in mutants) (m.id, m.line)], [(7, 8), (8, 8)]);
  });

  test('member and return mutants are made from names', () {
    const source = '''
import 'dart:math' as math;
String? name(List<String> xs) {
  if (xs.isEmpty) return null;
  return xs.first.trim();
}
int low(int a, int b) => math.min(a, b);
''';
    final made = {
      for (final m in fileMutants(source, keep: (_) => true))
        if (m.mutator == 'MethodExpression' || m.mutator == 'ReturnValue')
          '${m.mutator} ${source.substring(m.offset, m.end)} -> ${m.replacement}',
    };
    expect(made, {
      'MethodExpression isEmpty -> isNotEmpty',
      'MethodExpression first -> last',
      'MethodExpression .trim() -> ',
      'MethodExpression min -> max',
      "ReturnValue null -> 'mutated'",
      'ReturnValue xs.first.trim() -> null',
    });
  });

  test('point-in-time comparisons get their boundary moved', () {
    const source = '''
bool a(DateTime x, DateTime y) => x.isBefore(y);
bool b(DateTime? x, DateTime y) => x?.isAfter(y) ?? false;
bool c(DateTime x, DateTime y) => x.isBefore(y) || x.isAtSameMomentAs(y);
bool d(DateTime x, DateTime y) => y.isAtSameMomentAs(x) || y.isAfter(x);
bool e(DateTime x, DateTime y) => x.isBefore(y) || y.isAtSameMomentAs(x);
''';
    final made = [
      for (final m in fileMutants(source, keep: (_) => true))
        if (m.mutator == 'DateTimeBoundary')
          '${source.substring(m.offset, m.end)} -> ${m.replacement}',
    ];
    expect(made, [
      'x.isBefore(y) -> (!x.isAfter(y))',
      'x?.isAfter(y) -> (x?.isBefore(y) == false)',
      'x.isBefore(y) || x.isAtSameMomentAs(y) -> x.isBefore(y)',
      'y.isAtSameMomentAs(x) || y.isAfter(x) -> y.isAfter(x)',
      // Other operands: not the inclusive form, so the boundary moves.
      'x.isBefore(y) -> (!x.isAfter(y))',
    ]);
  });

  test('dates and times get the mutants of their typical bugs', () {
    const source = '''
import 'package:timezone/timezone.dart' as tz;
DateTime next(DateTime t) =>
    DateTime(t.year, t.month, t.day + 1, t.hour, t.minute);
DateTime start(DateTime t) => DateTime(t.year, t.month, t.day, 0, 0);
tz.TZDateTime inZone(DateTime t, tz.Location l) => tz.TZDateTime.from(t, l);
tz.TZDateTime relabel(DateTime t, tz.Location l) => tz.TZDateTime(l, t.year,
    t.month, t.day, t.hour, t.minute, t.second, t.millisecond, t.microsecond);
DateTime utc(DateTime t) => t.toUtc();
int order(int a, int b) => a.compareTo(b);
''';
    String flat(String text) => text.replaceAll(RegExp(r'\s+'), ' ');
    String show(SourceMutant m) =>
        '${m.mutator} ${flat(source.substring(m.offset, m.end))} -> '
        '${flat(m.replacement)}';
    const ours = {
      'CalendarDay',
      'TimePrecision',
      'TimeComponentsSwapped',
      'TimeZoneRelabel',
      'ConversionRemoved',
      'CompareSwapped',
    };
    final made = [
      for (final m in fileMutants(source, keep: (_) => true))
        if (ours.contains(m.mutator)) show(m),
    ];
    const next = 'DateTime(t.year, t.month, t.day + 1, t.hour, t.minute)';
    const relabel =
        'tz.TZDateTime(l, t.year, t.month, t.day, t.hour, t.minute, '
        't.second, t.millisecond, t.microsecond)';
    expect(made, [
      'CalendarDay $next -> DateTime(t.year, t.month, t.day, t.hour, t.minute).add(Duration(days: 1))',
      'TimePrecision $next -> DateTime(t.year, t.month, t.day + 1, t.hour)',
      'TimePrecision $next -> DateTime(t.year, t.month, t.day + 1)',
      'TimeComponentsSwapped $next -> DateTime(t.year, t.day + 1, t.month, t.hour, t.minute)',
      'TimeComponentsSwapped $next -> DateTime(t.year, t.month, t.day + 1, t.minute, t.hour)',
      // `start`: dropping literal zeros changes nothing; swapping them too.
      'TimeComponentsSwapped DateTime(t.year, t.month, t.day, 0, 0) -> DateTime(t.year, t.day, t.month, 0, 0)',
      'TimeZoneRelabel tz.TZDateTime.from(t, l) -> ((DateTime x) => tz.TZDateTime(l, x.year, x.month, x.day, x.hour, x.minute, x.second, x.millisecond, x.microsecond))(t)',
      for (final last in [
        't.millisecond',
        't.second',
        't.minute',
        't.hour',
        't.day',
      ])
        'TimePrecision $relabel -> ${relabel.substring(0, relabel.indexOf(last) + last.length)})',
      for (final (a, b) in [
        ('t.month', 't.day'),
        ('t.hour', 't.minute'),
        ('t.minute', 't.second'),
        ('t.second', 't.millisecond'),
        ('t.millisecond', 't.microsecond'),
      ])
        'TimeComponentsSwapped $relabel -> ${_swap(relabel, a, b)}',
      'TimeZoneRelabel $relabel -> tz.TZDateTime.from(t, l)',
      'ConversionRemoved .toUtc() -> ',
      'CompareSwapped a.compareTo(b) -> (b).compareTo(a)',
    ]);
  });

  test('the general operators of mutation tools are made from syntax', () {
    const source = r'''
void bits(int a, int b, List<int> out) {
  out.add(a & b);
  out.add(a ^ b | a);
  out.add(a << 1 >> b);
  out.add(a >>> 1 << 0);
  out.add(~a & a);
  var x = a;
  x &= b;
  x |= b;
  x ^= b;
  x <<= 1;
  x >>= 1;
  x >>>= 1;
  out.add(x);
}
Object logic(bool a, bool b, int? n) =>
    a && b || n != null && n > 0 || a && a;
Object arms(Object o) => switch (o) {
  int(isEven: true) => 'even',
  int() => 'odd',
  String s when s.length > 3 => 'big $s',
  String() when true => 'small',
  _ => 'small',
};
void cases(Object? o, int? m, List<Object?> out) {
  switch (o) {
    case int():
      out.add(1);
      break;
    case String() when m != null:
      out.add(m + 1);
    case bool():
    case double():
      out.add(2);
    case null:
      break;
    default:
      {
        out.add(3);
      }
  }
}
void loops(List<int> xs, List<int> out) {
  outer:
  for (final x in xs) {
    if (x < 0) break;
    while (x.isOdd) {
      if (x > 9) break outer;
      continue;
    }
    switch (x) {
      case 4:
        continue;
      case 6:
        break;
    }
  }
}
bool big(int x) => x > 9;
bool not(bool a) => !a;
bool both(bool a, bool b) => a | b;
int count(List<int> xs) => xs.length;
int one() => 1;
double ratio(int a, int b) {
  return a / b;
}
String name(Object o) => o.toString();
List<int> evens(List<int> xs) => xs.where((x) => x.isEven).toList();
Iterable<int> all(List<int> xs) => xs;
Map<String, int> index(List<String> xs) => {for (final x in xs) x: 1};
Future<Set<int>> later(List<int> xs) async => xs.toSet();
int? maybe(int x) => x;
Iterable<int> gen(int x) sync* {
  yield x;
}
int fail() => throw StateError('no');
class Key {
  Key(this.a);
  final int a;
  @override
  int get hashCode => a.hashCode;
}
void throws(int? x, List<int> out) {
  if (x == null) throw ArgumentError();
  try {
    out.add(x);
    throw StateError('x');
  } on StateError {
    out.add(0);
    rethrow;
  } on Object {
    rethrow;
  }
}
int last(int x) {
  if (x > 0) return x;
  throw StateError('x');
}
void cascades(List<int>? xs, StringBuffer b) {
  b..write(1)..write(2);
  b..write(3);
  final c = b..write(4);
  xs?..add(1)..add(2);
  print(c);
}
Object collections(List<int> xs, List<int>? ys) => [
  <int>{1, 2},
  {'a': 1},
  const <int>{},
  [...xs, ...?ys],
  {...xs},
  [if (xs.isEmpty) ...xs],
];
void lazy(Map<String, int> m, int? x) {
  m['a'] ??= 1;
  if (x == null) {
    x ??= 2;
  }
  print(m);
}
''';
    String flat(String text) => text.replaceAll(RegExp(r'\s+'), ' ');
    const ours = {
      'BitwiseOperator',
      'LogicalOperandDropped',
      'SwitchArmsSwapped',
      'PatternGuard',
      'CaseBodyRemoved',
      'BreakContinue',
      'ReturnDefault',
      'ThrowRemoved',
      'CascadeSectionRemoved',
      'CollectionEmptied',
      'SpreadRemoved',
      'AssignmentRemoved',
    };
    final made = [
      for (final m in fileMutants(source, keep: (_) => true))
        if (ours.contains(m.mutator))
          '${m.line} ${m.mutator} ${flat(source.substring(m.offset, m.end))} -> ${flat(m.replacement)}',
    ];
    const logic = 'a && b || n != null && n > 0';
    expect(made, [
      // A `&`, `^` or `|` next to another of them keeps its grouping. No
      // mutant: `<< 0` shifts nothing either way.
      '2 BitwiseOperator & -> |',
      '3 BitwiseOperator a ^ b | a -> ((a ^ b) & a)',
      '3 BitwiseOperator a ^ b -> (a & b)',
      '4 BitwiseOperator << -> >>',
      '4 BitwiseOperator >> -> <<',
      '5 BitwiseOperator >>> -> >>',
      '6 BitwiseOperator ~a -> a',
      '6 BitwiseOperator & -> |',
      '8 BitwiseOperator &= -> |=',
      '9 BitwiseOperator |= -> &=',
      '10 BitwiseOperator ^= -> &=',
      '11 BitwiseOperator <<= -> >>=',
      '12 BitwiseOperator >>= -> <<=',
      '13 BitwiseOperator >>>= -> >>=',
      // An operand that promotes `n` is never dropped, and `a && a` has
      // two equal operands.
      '17 LogicalOperandDropped $logic || a && a -> $logic',
      '17 LogicalOperandDropped $logic -> n != null && n > 0',
      '17 LogicalOperandDropped a && b -> a',
      '17 LogicalOperandDropped a && b -> b',
      '17 LogicalOperandDropped n != null && n > 0 -> n != null',
      // Not swapped: an arm whose value uses its own `s`, and equal values.
      // `when true` is BooleanLiteral's.
      "19 SwitchArmsSwapped 'even', int() => 'odd' -> 'odd', int() => 'even'",
      '21 PatternGuard s.length > 3 -> true',
      '21 PatternGuard s.length > 3 -> false',
      // No mutant: an empty case, `break;` alone, a block alone.
      '28 CaseBodyRemoved out.add(1); break; -> break;',
      '30 PatternGuard m != null -> (m != null) || true',
      '30 PatternGuard m != null -> (m != null) && false',
      '31 CaseBodyRemoved out.add(m + 1); -> break;',
      '34 CaseBodyRemoved out.add(2); -> break;',
      // No mutant: `break outer;`, and a `continue;` or `break;` of a case.
      '46 BreakContinue break; -> continue;',
      '49 BreakContinue continue; -> break;',
      '53 CaseBodyRemoved continue; -> break;',
      // No mutant: a comparison, a `!`, a literal, a nullable type, a
      // generator, a throw, a closure, `hashCode`.
      '61 ReturnDefault a | b -> !(a | b)',
      '61 BitwiseOperator | -> &',
      '62 ReturnDefault xs.length -> 0',
      '65 ReturnDefault a / b -> 0',
      "67 ReturnDefault o.toString() -> ''",
      '68 ReturnDefault xs.where((x) => x.isEven).toList() -> []',
      '69 ReturnDefault xs -> []',
      '70 CollectionEmptied {for (final x in xs) x: 1} -> {}',
      '71 ReturnDefault xs.toSet() -> {}',
      // No mutant: a guard that promotes `x`, a `rethrow;` alone, the
      // `throw` a function that returns an `int` ends with.
      "87 ThrowRemoved throw StateError('x'); -> ;",
      '90 ThrowRemoved rethrow; -> ;',
      '96 ReturnDefault x -> 0',
      // No mutant: the one section of a cascade statement. The `?..` of a
      // removed first section moves to the next.
      '100 CascadeSectionRemoved ..write(1) -> ',
      '100 CascadeSectionRemoved ..write(2) -> ',
      '102 CascadeSectionRemoved ..write(4) -> ',
      '103 CascadeSectionRemoved ?..add(1).. -> ?..',
      '103 CascadeSectionRemoved ..add(2) -> ',
      // No mutant: an empty set, the only element, a spread inside `if`.
      '107 CollectionEmptied {1, 2} -> {}',
      "108 CollectionEmptied {'a': 1} -> {}",
      '110 SpreadRemoved ...xs,  -> ',
      '110 SpreadRemoved , ...?ys -> ',
      '111 CollectionEmptied {...xs} -> {}',
      // No mutant: the only statement of a block.
      "115 AssignmentRemoved m['a'] ??= 1; -> ;",
    ]);
  });

  test('a mutant outside every body, or in a part, is not built in', () {
    final mutants = fileMutants(_shapes, keep: (_) => true);
    final built = buildSchemata(_shapes, mutants);
    final outside = [
      for (final m in mutants)
        if (m.line <= 4) m.id,
    ];
    expect(outside, isNotEmpty);
    expect(built.notBuiltIn.keys, containsAll(outside));
    expect(built.builtIn, isNot(contains(anyOf(outside))));

    const part = "part of 'x.dart';\nint f() => 1 + 2;\n";
    final partBuilt = buildSchemata(part, fileMutants(part, keep: (_) => true));
    expect(partBuilt.builtIn, isEmpty);
    expect(partBuilt.notBuiltIn.values.toSet(), {'the file is a part'});
  });

  test('compile errors are found as dart test and flutter test print them', () {
    final mutants = fileMutants(_shapes, keep: (_) => true);
    final built = buildSchemata(_shapes, mutants);
    final id = built.builtIn.first;
    final (start, _) = built.regions[id]!;
    final line = '\n'.allMatches(built.source.substring(0, start)).length + 2;
    for (final indent in ['', '  ', '\t']) {
      final output =
          'Failed to load "test/x_test.dart":\n'
          '${indent}lib/shapes.dart:$line:3: Error: Expected an identifier.\n';
      expect(
        compileErrorsIn(output, built, (path) => path == 'lib/shapes.dart').own,
        contains(id),
        reason: 'indent ${jsonEncode(indent)}',
      );
    }
  });

  test('the schemata parse, and locate each copy and each original', () {
    final mutants = fileMutants(_shapes, keep: (_) => true);
    final built = buildSchemata(_shapes, mutants);
    final parsed = parseString(
      content: built.source,
      throwIfDiagnostics: false,
    );
    expect(parsed.errors, isEmpty);
    for (final id in built.builtIn) {
      final (start, end) = built.regions[id]!;
      expect(built.mutantsAt(start), [id]);
      expect(built.source.substring(start, end), contains('== $id'));
    }
    for (final ((start, _), ids) in built.originals) {
      expect(built.mutantsAt(start), ids);
    }
    expect(built.mutantsAt(0), isEmpty);
    expect(built.source, contains('int $mutantSwitch = -1;'));
  });

  test(
    'with the switch on a mutant, the schemata compute what the mutant does',
    () async {
      final dir = Directory.systemTemp.createTempSync('sibyl_schemata_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final mutants = fileMutants(_shapes, keep: (_) => true);

      /// Runs `observe()` of [program] once per entry of [switches] in a
      /// spawned isolate, and returns what each run gave or threw, or the
      /// spawn error as the single entry.
      Future<List<String>> run(
        String name,
        String program,
        List<int> switches, {
        bool setSwitch = false,
      }) async {
        final file = File(p.join(dir.path, '$name.dart'))
          ..writeAsStringSync(
            '$_header$program${_harness(setSwitch: setSwitch)}',
          );
        final port = ReceivePort();
        try {
          final isolate = await Isolate.spawnUri(file.uri, [
            for (final id in switches) '$id',
          ], port.sendPort);
          final timer = Timer(const Duration(seconds: 5), () {
            isolate.kill(priority: Isolate.immediate);
            port.sendPort.send(['timeout']);
          });
          final out = (await port.first as List).cast<String>();
          timer.cancel();
          return out;
        } on IsolateSpawnException catch (e) {
          return ['spawn: ${e.message}'];
        } finally {
          port.close();
        }
      }

      // As the engine does: build in, compile, leave out what the compiler
      // refuses, again. The header shifts every line by two.
      final excluded = <int>{};
      late Schemata built;
      for (var attempt = 0; ; attempt++) {
        built = buildSchemata(_shapes, mutants, exclude: excluded);
        final [compiled] = await run('schemata$attempt', built.source, [
          -1,
        ], setSwitch: true);
        if (!compiled.startsWith('spawn: ')) break;
        final shifted = compiled.replaceAllMapped(
          RegExp(r'\S*schemata\d+\.dart:(\d+):'),
          (m) => '\nschemata.dart:${int.parse(m.group(1)!) - 2}:',
        );
        final found = compileErrorsIn(
          shifted,
          built,
          (path) => path == 'schemata.dart',
        );
        expect(found.functions, isEmpty, reason: shifted);
        expect(found.own, isNotEmpty, reason: shifted);
        expect(attempt, lessThan(3), reason: shifted);
        excluded.addAll(found.own);
      }
      final schemataProgram = built.source;
      // One isolate per switch: a mutant that loops must not hold up the
      // others.
      final viaSwitch = [
        for (final runs in await _pooled([
          for (final id in [-1, ...built.builtIn])
            () => run('s$id', schemataProgram, [id], setSwitch: true),
        ]))
          runs.single,
      ];
      expect(built.builtIn.length, greaterThan(30));

      final [original] = await run('original', _shapes, [0]);
      expect(viaSwitch.first, original);
      final byId = {for (final m in mutants) m.id: m};
      final direct = await _pooled([
        for (final id in built.builtIn)
          () => run('m$id', byId[id]!.applyTo(_shapes), [0]),
      ]);
      // A mutant that never ends runs out of time or of memory first,
      // whichever comes first on the machine.
      String ending(String out) =>
          out == 'throws OutOfMemoryError' ? 'timeout' : out;
      for (final (index, id) in built.builtIn.indexed) {
        final mutant = byId[id]!;
        expect(
          ending(viaSwitch[index + 1]),
          ending(direct[index].single),
          reason:
              '${mutant.mutator} at L${mutant.line}:${mutant.column} '
              "-> '${mutant.replacement}'",
        );
      }
    },
    // Two isolate compiles per mutant, for 300 and more mutants: seconds on
    // a fast machine, minutes on a shared CI runner.
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
