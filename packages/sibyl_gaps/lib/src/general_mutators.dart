import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'package:sibyl_gaps/src/mutation.dart';

/// The mutator names of [generalMutants]. None of them is the name of
/// another mutator.
const bitwiseOperator = 'BitwiseOperator';
const logicalOperandDropped = 'LogicalOperandDropped';
const switchArmsSwapped = 'SwitchArmsSwapped';
const patternGuard = 'PatternGuard';
const caseBodyRemoved = 'CaseBodyRemoved';
const breakContinue = 'BreakContinue';
const returnDefault = 'ReturnDefault';
const throwRemoved = 'ThrowRemoved';
const cascadeSectionRemoved = 'CascadeSectionRemoved';
const collectionEmptied = 'CollectionEmptied';
const spreadRemoved = 'SpreadRemoved';
const assignmentRemoved = 'AssignmentRemoved';

/// The operators of mature mutation tools (PIT, Stryker, cargo-mutants,
/// mutmut) that the ported ones lack, made from the syntax:
///
/// - `BitwiseOperator`: `&` ↔ `|`, `^` → `&`, `<<` ↔ `>>`, `>>>` → `>>`, the
///   same for their compound assignments, and `~x` → `x`.
/// - `LogicalOperandDropped`: `a && b` and `a || b` become `a` and `b`.
/// - `SwitchArmsSwapped`: two neighbouring arms of a switch expression swap
///   their values.
/// - `PatternGuard`: `when c` becomes `when true` and `when false`.
/// - `CaseBodyRemoved`: the statements of a switch statement case become
///   `break;`.
/// - `BreakContinue`: `break;` ↔ `continue;` in a loop.
/// - `ReturnDefault`: a value returned as a non-nullable `bool` is negated,
///   one returned as an `int`, `num`, `double` or `String` becomes `0` or
///   `''`, a `List`, `Iterable`, `Set` or `Map` becomes empty (inside
///   `Future<…>` for an `async` function).
/// - `ThrowRemoved`: the statement `throw x;` or `rethrow;` is taken away.
/// - `CascadeSectionRemoved`: one section of a cascade is taken away.
/// - `CollectionEmptied`: a set or map literal becomes `{}`.
/// - `SpreadRemoved`: `...xs` or `...?xs` is taken out of a collection
///   literal.
/// - `AssignmentRemoved`: the statement `x ??= y;` is taken away.
///
/// A mutant whose program another mutator already makes is left out where
/// the syntax shows it (a literal returned, the only statement of a
/// block), and so is one that obviously does not compile: a dropped operand
/// that promotes a variable, a removed `throw` that a promotion or a
/// returned value relies on, an arm value moved away from the variables
/// its pattern declares. A guard that promotes keeps the promotion, as
/// ConditionalExpression does. The compiler finds the others that do not
/// compile.
List<Mutation> generalMutants(CompilationUnit unit, String source) {
  final finder = _Finder(source);
  unit.accept(finder);
  return inSourceOrder(finder.mutants);
}

const _bitwise = {
  '&': '|',
  '|': '&',
  '^': '&',
  '<<': '>>',
  '>>': '<<',
  '>>>': '>>',
};

const _bitwiseAssignment = {
  '&=': '|=',
  '|=': '&=',
  '^=': '&=',
  '<<=': '>>=',
  '>>=': '<<=',
  '>>>=': '>>=',
};

/// `&`, `^` and `|`: each binds at its own precedence, so one in place of
/// another can regroup the operands around it.
const _bitwiseBand = {'&', '^', '|'};

const _shifts = {'<<', '>>', '>>>'};

/// The operators whose negation EqualityOperator already makes.
const _comparisons = {'==', '!=', '<', '<=', '>', '>='};

bool _isNullTest(Expression expression) =>
    expression is BinaryExpression &&
    (expression.operator.lexeme == '==' ||
        expression.operator.lexeme == '!=') &&
    (expression.leftOperand is NullLiteral ||
        expression.rightOperand is NullLiteral);

class _PromotionFinder() extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (_isNullTest(node)) {
      found = true;
    }
    super.visitBinaryExpression(node);
  }

  @override
  void visitIsExpression(IsExpression node) {
    found = true;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// True when [condition] holds a test that promotes a variable (`x != null`,
/// `x is T`): the code that follows depends on the test staying there.
bool _promotes(Expression condition) {
  final finder = _PromotionFinder();
  condition.accept(finder);
  return finder.found;
}

/// The names of the variables [node] declares (a pattern) or the
/// identifiers it uses (an expression), by [declared].
Set<String> _names(AstNode node, {required bool declared}) {
  final finder = _NameFinder(declared: declared);
  node.accept(finder);
  return finder.names;
}

class _NameFinder({required final bool declared})
    extends RecursiveAstVisitor<void> {
  final names = <String>{};

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    if (declared) names.add(node.name.lexeme);
    super.visitDeclaredVariablePattern(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (!declared) names.add(node.name);
  }
}

/// The declared return type of the declaration [body] belongs to, as text
/// without spaces and unwrapped from `Future<…>` for an `async` one, or
/// `null` (a closure, a constructor, a setter, or no declared type).
String? _declared(FunctionBody body) {
  final parent = body.parent;
  final TypeAnnotation? type;
  if (parent is MethodDeclaration) {
    type = parent.returnType;
  } else if (parent is FunctionExpression &&
      parent.parent is FunctionDeclaration) {
    type = (parent.parent! as FunctionDeclaration).returnType;
  } else {
    return null;
  }
  var text = type?.toSource().replaceAll(RegExp(r'\s+'), '');
  if (text == null) return null;
  if (body.isAsynchronous) {
    final inner = RegExp(r'^(?:Future|FutureOr)<(.*)>$').firstMatch(text);
    if (inner == null) return null;
    text = inner.group(1)!;
  }
  return text;
}

/// True when a function body declared to return [type] may end without
/// `return`; `null` is a type that is not declared.
bool _mayEndWithoutValue(String? type) =>
    type == null ||
    type == 'void' ||
    type == 'dynamic' ||
    type == 'Null' ||
    type.endsWith('?');

class _Finder(final String source) extends RecursiveAstVisitor<void> {
  final mutants = <Mutation>[];

  void _add(String mutator, int offset, int end, String replacement) =>
      mutants.add(Mutation(mutator, offset, end, replacement));

  void _node(String mutator, AstNode node, String replacement) =>
      _add(mutator, node.offset, node.end, replacement);

  void _token(String mutator, Token token, String replacement) =>
      _add(mutator, token.offset, token.end, replacement);

  String _text(AstNode node) => source.substring(node.offset, node.end);

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitAssertStatement(AssertStatement node) {}

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  // ---- operators ----------------------------------------------------------

  bool _inBand(AstNode node) =>
      node is BinaryExpression && _bitwiseBand.contains(node.operator.lexeme);

  /// [operand] as text that keeps its grouping next to any of `&`, `^`, `|`.
  String _operand(Expression operand) =>
      _inBand(operand) ? '(${_text(operand)})' : _text(operand);

  @override
  void visitBinaryExpression(BinaryExpression node) {
    final operator = node.operator.lexeme;
    final left = node.leftOperand;
    final right = node.rightOperand;
    final same = _text(left) == _text(right);
    final bitwise = _bitwise[operator];
    // `x << 0` shifts nothing either way.
    final noShift =
        _shifts.contains(operator) &&
        right is IntegerLiteral &&
        right.value == 0;
    if (bitwise != null && !same && !noShift) {
      if (_bitwiseBand.contains(operator) &&
          (_inBand(node.parent!) || _inBand(left) || _inBand(right))) {
        // `a & b ^ c` → `(a | b) ^ c`, not `a | (b ^ c)`.
        _node(
          bitwiseOperator,
          node,
          '(${_operand(left)} $bitwise ${_operand(right)})',
        );
      } else {
        _token(bitwiseOperator, node.operator, bitwise);
      }
    }
    if ((operator == '&&' || operator == '||') && !same) {
      // An operand that promotes a variable stays: the other one, or the
      // code after the test, relies on it.
      if (!_promotes(right)) _node(logicalOperandDropped, node, _text(left));
      if (!_promotes(left)) _node(logicalOperandDropped, node, _text(right));
    }
    super.visitBinaryExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (node.operator.lexeme == '~') {
      _node(bitwiseOperator, node, _text(node.operand));
    }
    super.visitPrefixExpression(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final bitwise = _bitwiseAssignment[node.operator.lexeme];
    if (bitwise != null) {
      _token(bitwiseOperator, node.operator, bitwise);
    }
    super.visitAssignmentExpression(node);
  }

  // ---- switches -----------------------------------------------------------

  /// True when [from]'s value uses a variable its pattern declares and
  /// [to]'s pattern does not: moved there, it would not compile.
  bool _usesOwnVariables(SwitchExpressionCase from, SwitchExpressionCase to) {
    final own = _names(from.guardedPattern.pattern, declared: true)
      ..removeAll(_names(to.guardedPattern.pattern, declared: true));
    return own.isNotEmpty &&
        own.intersection(_names(from.expression, declared: false)).isNotEmpty;
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    final cases = node.cases;
    for (var index = 0; index + 1 < cases.length; index++) {
      final a = cases[index];
      final b = cases[index + 1];
      final ta = _text(a.expression);
      final tb = _text(b.expression);
      if (ta == tb || _usesOwnVariables(a, b) || _usesOwnVariables(b, a)) {
        continue;
      }
      _add(
        switchArmsSwapped,
        a.expression.offset,
        b.expression.end,
        '$tb${source.substring(a.expression.end, b.expression.offset)}$ta',
      );
    }
    super.visitSwitchExpression(node);
  }

  @override
  void visitWhenClause(WhenClause node) {
    final condition = node.expression;
    // `when true`: BooleanLiteral makes the same change.
    if (condition is! BooleanLiteral) {
      // As ConditionalExpression does: a form that keeps the promotion
      // that still holds.
      final promotes = _promotes(condition);
      final text = _text(condition);
      _node(patternGuard, condition, promotes ? '($text) || true' : 'true');
      _node(patternGuard, condition, promotes ? '($text) && false' : 'false');
    }
    super.visitWhenClause(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    for (final member in node.members) {
      final statements = member.statements;
      if (statements.isEmpty) continue;
      // `break;` already; a block alone is emptied by BlockStatement.
      if (statements.length == 1 &&
          ((statements.single is BreakStatement &&
                  (statements.single as BreakStatement).label == null) ||
              statements.single is Block)) {
        continue;
      }
      _add(
        caseBodyRemoved,
        statements.first.offset,
        statements.last.end,
        'break;',
      );
    }
    super.visitSwitchStatement(node);
  }

  // ---- loops --------------------------------------------------------------

  /// True when the nearest statement that an unlabelled `break` or
  /// `continue` at [node] belongs to is a loop, not a switch.
  bool _inLoop(AstNode node) {
    for (var at = node.parent; at != null; at = at.parent) {
      if (at is ForStatement || at is WhileStatement || at is DoStatement) {
        return true;
      }
      if (at is SwitchStatement || at is FunctionBody) return false;
    }
    return false;
  }

  @override
  void visitBreakStatement(BreakStatement node) {
    if (node.label == null && _inLoop(node)) {
      _node(breakContinue, node, 'continue;');
    }
  }

  @override
  void visitContinueStatement(ContinueStatement node) {
    if (node.label == null && _inLoop(node)) {
      _node(breakContinue, node, 'break;');
    }
  }

  // ---- returned values ----------------------------------------------------

  /// The default for a value of the declared type [type], or `null` when
  /// [value] needs no mutant of this kind.
  String? _default(String type, Expression value) {
    if (RegExp(r'^(?:List|Iterable)(?:<.*>)?$').hasMatch(type)) return '[]';
    if (RegExp(r'^(?:Set|Map)(?:<.*>)?$').hasMatch(type)) return '{}';
    return switch (type) {
      // EqualityOperator negates a comparison, BooleanLiteral drops a `!`.
      'bool'
          when !(value is BinaryExpression &&
                  _comparisons.contains(value.operator.lexeme)) &&
              !(value is PrefixExpression && value.operator.lexeme == '!') =>
        '!(${_text(value)})',
      'int' || 'num' || 'double' => '0',
      'String' => "''",
      _ => null,
    };
  }

  void _returned(Expression value) {
    // A literal has mutators of its own; a thrown value returns nothing.
    if (value is Literal || value is ThrowExpression) return;
    final body = value.thisOrAncestorOfType<FunctionBody>();
    if (body == null || body.isGenerator) return;
    final owner = body.parent;
    // A constant hash code is still a correct one.
    if (owner is MethodDeclaration && owner.name.lexeme == 'hashCode') return;
    final type = _declared(body);
    if (type == null) return;
    final replacement = _default(type, value);
    if (replacement != null) _node(returnDefault, value, replacement);
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    final value = node.expression;
    if (value != null) _returned(value);
    super.visitReturnStatement(node);
  }

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {
    _returned(node.expression);
    super.visitExpressionFunctionBody(node);
  }

  // ---- statements taken away ----------------------------------------------

  /// True when [node] is the only statement of a block: emptying the block
  /// (BlockStatement) is the same mutant.
  bool _alone(Statement node) {
    final parent = node.parent;
    return parent is Block && parent.statements.length == 1;
  }

  /// True when taking the `throw` [node] away leaves the code after it
  /// without what it relies on: it is a guard of a test that promotes a
  /// variable, or the end of a function that must return a value.
  bool _throwNeeded(Statement node) {
    var branch = node as AstNode;
    final parent = node.parent;
    if (parent is Block && parent.statements.last == node) {
      final owner = parent.parent;
      if (owner is BlockFunctionBody) {
        return !owner.isGenerator && !_mayEndWithoutValue(_declared(owner));
      }
      branch = parent;
    }
    final test = branch.parent;
    return test is IfStatement &&
        test.caseClause == null &&
        _promotes(test.expression);
  }

  @override
  void visitExpressionStatement(ExpressionStatement node) {
    final expression = node.expression;
    if ((expression is ThrowExpression || expression is RethrowExpression) &&
        !_alone(node) &&
        !_throwNeeded(node)) {
      _node(throwRemoved, node, ';');
    }
    if (expression is AssignmentExpression &&
        expression.operator.lexeme == '??=' &&
        !_alone(node)) {
      _node(assignmentRemoved, node, ';');
    }
    super.visitExpressionStatement(node);
  }

  @override
  void visitCascadeExpression(CascadeExpression node) {
    final sections = node.cascadeSections;
    // `a..b();` with one section is `a.b();`: RemoveCall's job.
    if (sections.length >= 2 || node.parent is! ExpressionStatement) {
      for (final (index, section) in sections.indexed) {
        if (index == 0 &&
            section.beginToken.lexeme == '?..' &&
            sections.length > 1) {
          // `a?..b()..c()` → `a?..c()`: the next section takes the `?`.
          _add(
            cascadeSectionRemoved,
            section.offset,
            sections[1].beginToken.end,
            '?..',
          );
        } else {
          _node(cascadeSectionRemoved, section, '');
        }
      }
    }
    super.visitCascadeExpression(node);
  }

  // ---- collections --------------------------------------------------------

  /// `...xs` taken out of [elements], with the comma that separates it.
  /// The only element is left: the emptied collection is the same mutant.
  void _spreads(NodeList<CollectionElement> elements) {
    if (elements.length < 2) return;
    for (final (index, element) in elements.indexed) {
      if (element is! SpreadElement) continue;
      if (index + 1 < elements.length) {
        _add(spreadRemoved, element.offset, elements[index + 1].offset, '');
      } else {
        _add(spreadRemoved, elements[index - 1].end, element.end, '');
      }
    }
  }

  @override
  void visitListLiteral(ListLiteral node) {
    // ArrayDeclaration empties a list.
    _spreads(node.elements);
    super.visitListLiteral(node);
  }

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    if (node.elements.isNotEmpty) {
      _add(collectionEmptied, node.leftBracket.offset, node.end, '{}');
    }
    _spreads(node.elements);
    super.visitSetOrMapLiteral(node);
  }
}
