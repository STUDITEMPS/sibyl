import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';

/// Flags clock and RNG reads inside the `model:` and `check:` arguments of
/// `oracleProperty` (package:sibyl) and `oracleWidgetProperty`
/// (package:sibyl_flutter).
///
/// Matching is on resolved elements (declaring library + name), not on
/// lexemes, so import prefixes and aliases are handled and look-alikes from
/// other libraries are not flagged. Banned:
/// - `DateTime.now` and `DateTime.timestamp` (dart:core): calls and
///   tear-offs.
/// - `Random` (dart:math), `Timer` (dart:async), `Stopwatch` (dart:core):
///   any constructor call or tear-off, and any static method call.
/// - `Clock.now` (package:clock), which covers `clock.now()`.
///
/// Known limits, each pinned by a test:
/// - Only code written inline in those arguments is checked. A `model:` that
///   names a function declared elsewhere (`model: expectedFor`), or calls a
///   helper that reads the clock, is not followed.
/// - A `Random` or `Stopwatch` created outside the argument and captured in
///   it is not flagged: only its construction is banned, so a captured
///   `rng.nextInt(10)` passes.
/// - Only `Clock.now` is banned on a `Clock`. Its other readers, such as
///   `clock.agoBy`, `clock.fromNowBy` or `clock.daysAgo`, read the clock too
///   but are not flagged.
class PureModel() extends AnalysisRule {
  static const LintCode code = LintCode(
    'pure_model',
    "Oracle models and checks must be pure; '{0}' is not.",
    correctionMessage: 'Derive the value from the history instead.',
  );

  this
    : super(
        name: 'pure_model',
        description: 'Oracle models and checks must not read clocks or RNGs.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addMethodInvocation(this, _OracleCallVisitor(this));
  }
}

/// The oracle entry points, keyed by name, with their package URI prefix.
const _oracles = {
  'oracleProperty': 'package:sibyl/',
  'oracleWidgetProperty': 'package:sibyl_flutter/',
};

/// The arguments that must be pure.
const _pureArguments = {'model', 'check'};

/// Banned classes: every constructor and static method is impure.
const _bannedClasses = {
  ('dart:math', 'Random'),
  ('dart:async', 'Timer'),
  ('dart:core', 'Stopwatch'),
};

/// The `DateTime` constructors that read the clock.
const _dateTimeClockReaders = {'now', 'timestamp'};

class _OracleCallVisitor(final AnalysisRule rule)
    extends SimpleAstVisitor<void> {
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final element = node.methodName.element;
    final prefix = _oracles[element?.name];
    if (element is! TopLevelFunctionElement || prefix == null) return;
    final uri = element.library.uri.toString();
    if (!uri.startsWith(prefix)) return;
    for (final argument in node.argumentList.arguments) {
      if (argument is NamedArgument &&
          _pureArguments.contains(argument.name.lexeme)) {
        argument.argumentExpression.accept(_BannedApiVisitor(rule));
      }
    }
  }
}

class _BannedApiVisitor(final AnalysisRule rule)
    extends RecursiveAstVisitor<void> {
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _checkConstructor(node, node.constructorName.element);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitConstructorReference(ConstructorReference node) {
    _checkConstructor(node, node.constructorName.element);
    super.visitConstructorReference(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final element = node.methodName.element;
    if (element is ExecutableElement) {
      final owner = element.enclosingElement;
      if (element.isStatic && _isBannedClass(owner)) {
        rule.reportAtNode(node, arguments: [owner!.name!]);
      } else if (element.name == 'now' &&
          _isClass(owner, 'package:clock/', 'Clock')) {
        rule.reportAtNode(node, arguments: ['clock.now']);
      }
    }
    super.visitMethodInvocation(node);
  }

  void _checkConstructor(AstNode node, ConstructorElement? constructor) {
    if (constructor == null) return;
    final owner = constructor.enclosingElement;
    if (_isBannedClass(owner)) {
      rule.reportAtNode(node, arguments: [owner.name!]);
    } else if (_dateTimeClockReaders.contains(constructor.name) &&
        _isClass(owner, 'dart:core', 'DateTime')) {
      rule.reportAtNode(node, arguments: ['DateTime.${constructor.name}']);
    }
  }

  static bool _isBannedClass(Element? element) =>
      _bannedClasses.any((c) => _isClass(element, c.$1, c.$2));

  /// Whether [element] is the class [name] declared in a library whose URI
  /// starts with [uriPrefix].
  static bool _isClass(Element? element, String uriPrefix, String name) =>
      element is InterfaceElement &&
      element.name == name &&
      element.library.uri.toString().startsWith(uriPrefix);
}
