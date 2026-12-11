import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'package:sibyl_gaps/src/mutation.dart';

/// The mutator names of [timeMutants].
const calendarDay = 'CalendarDay';
const timePrecision = 'TimePrecision';
const timeComponentsSwapped = 'TimeComponentsSwapped';
const timeZoneRelabel = 'TimeZoneRelabel';
const conversionRemoved = 'ConversionRemoved';
const compareSwapped = 'CompareSwapped';

/// Mutants for the ways code with dates and times goes wrong, made from
/// names. Each brings back a kind of bug that oracles of real code found:
///
/// - `CalendarDay`: a date built with `day ± n` (the same wall clock on
///   another calendar day) becomes the date without it, moved by `n` times
///   24 hours: `DateTime(y, m, d + 1, h)` → `DateTime(y, m, d, h).add(
///   Duration(days: 1))`. Across a daylight saving change the two differ.
/// - `TimePrecision`: a date built with time components loses the finest
///   ones, from the hour down to the microsecond: truncated to the day,
///   the hour, the minute, the second or the millisecond.
/// - `TimeComponentsSwapped`: two neighbouring components of a date
///   constructor swap places: month and day, hour and minute, minute and
///   second, second and millisecond, millisecond and microsecond.
/// - `TimeZoneRelabel`: `TZDateTime.from(x, l)` (the same instant in `l`)
///   becomes `x`'s wall clock read as a time in `l`, and the other way
///   round for `TZDateTime(l, x.year, x.month, …, x.microsecond)` (or the
///   fields of `this`).
/// - `ConversionRemoved`: `x.toUtc()` and `x.toLocal()` become `x`.
/// - `CompareSwapped`: `a.compareTo(b)` → `b.compareTo(a)`: the order turns
///   around.
///
/// A mutant on a type that has no such member or constructor is refused by
/// the compiler.
List<Mutation> timeMutants(CompilationUnit unit, String source) {
  final prefixes = {
    for (final directive in unit.directives)
      if (directive is ImportDirective) ?directive.prefix?.name,
  };
  final finder = _Finder(source, prefixes);
  unit.accept(finder);
  return inSourceOrder(finder.mutants);
}

const _dateTypes = {'DateTime', 'TZDateTime'};

/// The components of a date constructor, in order, from `year`.
const _components = [
  'year',
  'month',
  'day',
  'hour',
  'minute',
  'second',
  'millisecond',
  'microsecond',
];

/// A call of a date constructor: its positional arguments, and the index of
/// the `year` among them (`TZDateTime(location, year, …)` has one before).
typedef _DateCall = ({
  AstNode node,
  ArgumentList arguments,
  int first,
  String type,
  String? named,
});

class _Finder(final String source, final Set<String> importPrefixes)
    extends RecursiveAstVisitor<void> {
  final mutants = <Mutation>[];

  String _text(AstNode node) => source.substring(node.offset, node.end);

  void _add(String mutator, AstNode node, String replacement) =>
      mutants.add(Mutation(mutator, node.offset, node.end, replacement));

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitAssertStatement(AssertStatement node) {}

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  /// [type] and [named] as a date constructor call [node], or `null`.
  _DateCall? _dateCall(
    AstNode node,
    ArgumentList arguments,
    String type,
    String? named,
  ) {
    if (!_dateTypes.contains(type)) return null;
    if (arguments.arguments.any((argument) => argument is NamedArgument)) {
      return null;
    }
    // `TZDateTime(location, year, …)`; `DateTime(year, …)`, `.utc(year, …)`,
    // `TZDateTime.utc(year, …)`, `TZDateTime.local(year, …)`.
    final first = type == 'TZDateTime' && named == null ? 1 : 0;
    if (named != null && named != 'utc' && named != 'local') return null;
    if (arguments.arguments.length <= first) return null;
    return (
      node: node,
      arguments: arguments,
      first: first,
      type: type,
      named: named,
    );
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final constructor = node.constructorName;
    final call = _dateCall(
      node,
      node.argumentList,
      constructor.type.name.lexeme,
      constructor.name?.name,
    );
    // A `const` date cannot take `.add(…)` or lose arguments at run time.
    if (call != null && !node.isConst) _date(call);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    final name = node.methodName.name;
    _DateCall? call;
    if (!node.isCascaded && node.operator?.lexeme != '?.') {
      if (target == null) {
        call = _dateCall(node, node.argumentList, name, null);
      } else if (target is SimpleIdentifier) {
        call = importPrefixes.contains(target.name)
            ? _dateCall(node, node.argumentList, name, null)
            : _dateCall(node, node.argumentList, target.name, name);
      } else if (target is PrefixedIdentifier &&
          importPrefixes.contains(target.prefix.name)) {
        call = _dateCall(node, node.argumentList, target.identifier.name, name);
      }
    }
    if (call != null) {
      _date(call);
    } else if (target != null &&
        !node.isCascaded &&
        node.argumentList.arguments.isEmpty &&
        (name == 'toUtc' || name == 'toLocal')) {
      mutants.add(Mutation(conversionRemoved, target.end, node.end, ''));
    } else if (target != null &&
        !node.isCascaded &&
        node.operator?.lexeme == '.' &&
        name == 'compareTo' &&
        node.argumentList.arguments.length == 1) {
      final argument = node.argumentList.arguments.single;
      _add(
        compareSwapped,
        node,
        '(${_text(argument)}).compareTo(${_text(target)})',
      );
    }
    if (call == null && name == 'from' && _isTz(target)) _from(node);
    super.visitMethodInvocation(node);
  }

  bool _isTz(Expression? target) =>
      (target is SimpleIdentifier && target.name == 'TZDateTime') ||
      (target is PrefixedIdentifier &&
          importPrefixes.contains(target.prefix.name) &&
          target.identifier.name == 'TZDateTime');

  /// `TZDateTime.from(x, l)` → `x`'s wall clock in `l`.
  void _from(MethodInvocation node) {
    final arguments = node.argumentList.arguments;
    if (arguments.length != 2 || arguments.any((a) => a is NamedArgument)) {
      return;
    }
    final constructor = _text(node.target!);
    final location = _text(arguments[1]);
    final fields = [for (final c in _components) 'x.$c'].join(', ');
    _add(
      timeZoneRelabel,
      node,
      '((DateTime x) => $constructor($location, $fields))(${_text(arguments[0])})',
    );
  }

  void _date(_DateCall call) {
    final arguments = call.arguments.arguments;
    final components = arguments.sublist(call.first);
    String rebuilt(List<String> parts) {
      final head = _text(call.node)
          .substring(0, call.arguments.offset - call.node.offset);
      return '$head(${parts.join(', ')})';
    }

    final texts = [for (final argument in arguments) _text(argument)];

    // CalendarDay: `day ± n` → the date on `day`, moved by n × 24 h.
    if (components.length >= 3) {
      final day = components[2].argumentExpression.unParenthesized;
      if (day is BinaryExpression &&
          (day.operator.lexeme == '+' || day.operator.lexeme == '-')) {
        final parts = [...texts];
        parts[call.first + 2] = _text(day.leftOperand);
        final move = day.operator.lexeme == '+' ? 'add' : 'subtract';
        _add(
          calendarDay,
          call.node,
          '${rebuilt(parts)}.$move(Duration(days: ${_text(day.rightOperand)}))',
        );
      }
    }

    // TimePrecision: from the hour on, the finer components go (unless all
    // of them are literal zeros: nothing would change).
    for (var index = components.length - 1; index >= 3; index--) {
      final dropped = components.sublist(index);
      final zeros = dropped.every(
        (c) => switch (c.argumentExpression) {
          IntegerLiteral(value: 0) => true,
          _ => false,
        },
      );
      if (zeros) continue;
      _add(
        timePrecision,
        call.node,
        rebuilt(texts.sublist(0, call.first + index)),
      );
    }

    // TimeComponentsSwapped: neighbours that mean different things.
    for (final (a, b) in const [(1, 2), (3, 4), (4, 5), (5, 6), (6, 7)]) {
      if (b >= components.length) continue;
      final ta = texts[call.first + a];
      final tb = texts[call.first + b];
      if (ta == tb) continue;
      final parts = [...texts];
      parts[call.first + a] = tb;
      parts[call.first + b] = ta;
      _add(timeComponentsSwapped, call.node, rebuilt(parts));
    }

    // TimeZoneRelabel the other way: `TZDateTime(l, x.year, x.month, …)`
    // (x's wall clock in l) → `TZDateTime.from(x, l)` (x's instant in l).
    if (call.type == 'TZDateTime' && call.named == null) {
      String? of;
      for (final (index, component) in components.indexed) {
        final field = component.argumentExpression.unParenthesized;
        final String name;
        final String owner;
        if (field is SimpleIdentifier) {
          name = field.name;
          owner = 'this';
        } else if (field is PrefixedIdentifier) {
          name = field.identifier.name;
          owner = field.prefix.name;
        } else if (field is PropertyAccess && field.operator.lexeme == '.') {
          name = field.propertyName.name;
          owner = _text(field.realTarget);
        } else {
          of = null;
          break;
        }
        if (name != _components[index] || (of != null && owner != of)) {
          of = null;
          break;
        }
        of = owner;
      }
      if (of != null && components.length == _components.length) {
        final head = _text(call.node)
            .substring(0, call.arguments.offset - call.node.offset);
        _add(timeZoneRelabel, call.node, '$head.from($of, ${texts.first})');
      }
    }
  }
}
