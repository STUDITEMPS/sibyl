// Ported from dart_mutant 0.2.2 (https://pub.dev/packages/dart_mutant),
// whose mutants sibyl_gaps made until it owned its mutators. Under its
// license:
//
// MIT License
//
// Copyright (c) 2026 Takuto Tanaka
//
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of this software and associated documentation files (the
// "Software"), to deal in the Software without restriction, including
// without limitation the rights to use, copy, modify, merge, publish,
// distribute, sublicense, and/or sell copies of the Software, and to permit
// persons to whom the Software is furnished to do so, subject to the
// following conditions:
//
// The above copyright notice and this permission notice shall be included
// in all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
// OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN
// NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
// OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
// USE OR OTHER DEALINGS IN THE SOFTWARE.

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'package:sibyl_gaps/src/mutation.dart';

/// The names of the mutators in this file. None of them is a name of a
/// syntax mutator.
const numberLiteral = 'NumberLiteral';
const constantNumberLiteral = 'ConstantNumberLiteral';
const guardAlwaysTaken = 'GuardAlwaysTaken';
const guardThrows = 'GuardThrows';
const guardResultSwapped = 'GuardResultSwapped';
const branchCopied = 'BranchCopied';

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
/// `x is T`): the conditions whose syntax mutants mostly do not compile.
bool _promotes(Expression condition) {
  final finder = _PromotionFinder();
  condition.accept(finder);
  return finder.found;
}

/// True when [statement] can be put in front of an `else` without taking
/// that `else` for itself: a block, or a statement that ends in `;` and has
/// no statement inside.
bool _standsAlone(Statement statement) =>
    statement is Block ||
    statement is ReturnStatement ||
    statement is ExpressionStatement ||
    statement is BreakStatement ||
    statement is ContinueStatement;

/// True when control never gets past [statement].
bool _exits(Statement statement) {
  if (statement is ReturnStatement ||
      statement is ContinueStatement ||
      statement is BreakStatement) {
    return true;
  }
  if (statement is ExpressionStatement) {
    return statement.expression is ThrowExpression ||
        statement.expression is RethrowExpression;
  }
  if (statement is Block) {
    return statement.statements.isNotEmpty && _exits(statement.statements.last);
  }
  return false;
}

class _Finder(final String source) extends RecursiveAstVisitor<void> {
  final mutants = <Mutation>[];

  void _add(String mutator, int offset, int end, String replacement) =>
      mutants.add(Mutation(mutator, offset, end, replacement));

  void _node(String mutator, AstNode node, String replacement) =>
      _add(mutator, node.offset, node.end, replacement);

  String _text(AstNode node) => source.substring(node.offset, node.end);

  // What the syntax mutators leave alone is left alone here. (A directive
  // holds nothing these mutators look for outside its annotations.)
  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitAssertStatement(AssertStatement node) {}

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  // ---- numbers ----------------------------------------------------------

  /// The mutator for a number at [node]: one of its own for the value of a
  /// named constant (`const retries = 3;`, `static const limit = 10;`), so
  /// that those can be told apart from a number inside the logic.
  String _numberMutator(AstNode node) {
    final variable = node.thisOrAncestorOfType<VariableDeclaration>();
    final list = variable?.parent;
    if (list is! VariableDeclarationList || !list.isConst) {
      return numberLiteral;
    }
    final declaration = list.parent;
    final named =
        declaration is TopLevelVariableDeclaration ||
        (declaration is FieldDeclaration && declaration.isStatic);
    return named ? constantNumberLiteral : numberLiteral;
  }

  @override
  void visitIntegerLiteral(IntegerLiteral node) {
    final value = node.value;
    // `null`: the literal does not fit an int.
    if (value != null) {
      final mutator = _numberMutator(node);
      _node(mutator, node, '${value + 1}');
      if (value > 0) {
        _node(mutator, node, '${value - 1}');
      }
    }
  }

  @override
  void visitDoubleLiteral(DoubleLiteral node) {
    final value = node.value;
    // Above 2^53 the next double is the same double: nothing would change.
    if (value.isFinite && value + 1 != value) {
      final mutator = _numberMutator(node);
      _node(mutator, node, '${value + 1}');
      if (value > 0) {
        // `a-0.5` → `a--0.5` would be another program altogether.
        final less = value - 1;
        _node(mutator, node, less < 0 ? '($less)' : '$less');
      }
    }
  }

  // ---- null tests and type tests ----------------------------------------
  //
  // The syntax mutants of `if (x == null) return …;` (`(c) || true`, the
  // flipped test, the emptied block) mostly do not compile: the code after
  // the guard relies on the promotion. These say the same things in a form
  // that keeps the promotion.

  @override
  void visitIfStatement(IfStatement node) {
    if (node.caseClause == null && _promotes(node.expression)) {
      final then = node.thenStatement;
      final otherwise = node.elseStatement;
      if (otherwise == null && _exits(then)) {
        // The guard is taken whatever the test says: what `(c) || true`
        // means. `else <then>` alone would leave the rest unreachable, and
        // unreachable code is checked without the promotion; a test that
        // the flow analysis does not evaluate keeps the rest reachable.
        _node(
          guardAlwaysTaken,
          then,
          '${_text(then)} else if (1 == 1) ${_text(then)}',
        );
        // The guard no longer decides anything for the value it lets
        // through: what the emptied block means.
        _node(guardThrows, then, "{ throw StateError('mutant'); }");
        _swapWithNextGuard(node);
      } else if (otherwise != null) {
        final a = _text(then);
        final b = _text(otherwise);
        // A statement that can end in an `if` (`else if (…) …`, a loop
        // without braces) cannot stand where the first branch is without
        // changing which `else` belongs to which `if`.
        if (a != b && _standsAlone(otherwise)) {
          _node(branchCopied, then, b);
          _node(branchCopied, otherwise, a);
        }
      }
    }
    super.visitIfStatement(node);
  }

  /// Two guards in a row (`if (a == null) return x; if (b == null) return
  /// y;`): each gets the result of the other.
  void _swapWithNextGuard(IfStatement node) {
    final parent = node.parent;
    if (parent is! Block) {
      return;
    }
    final index = parent.statements.indexOf(node);
    if (index + 1 >= parent.statements.length) {
      return;
    }
    final next = parent.statements[index + 1];
    if (next is! IfStatement ||
        next.elseStatement != null ||
        next.caseClause != null ||
        !_exits(next.thenStatement)) {
      return;
    }
    final a = _text(node.thenStatement);
    final b = _text(next.thenStatement);
    if (a == b) {
      return;
    }
    _node(guardResultSwapped, node.thenStatement, b);
    _node(guardResultSwapped, next.thenStatement, a);
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    if (_promotes(node.condition)) {
      final a = _text(node.thenExpression);
      final b = _text(node.elseExpression);
      if (a != b) {
        _node(branchCopied, node.thenExpression, b);
        _node(branchCopied, node.elseExpression, a);
      }
    }
    super.visitConditionalExpression(node);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    // One operand of `a == null || b == null`: the test stays, and the
    // value it used to send away is refused instead.
    final parent = node.parent;
    if (_isNullTest(node) &&
        node.operator.lexeme == '==' &&
        parent is BinaryExpression &&
        parent.operator.lexeme == '||') {
      _node(
        guardThrows,
        node,
        "(${_text(node)} && (throw StateError('mutant')))",
      );
    }
    super.visitBinaryExpression(node);
  }
}

/// The number, guard and branch mutants of [unit] (of [source]), in the
/// order of the source. They need no types.
///
/// - A number becomes the next and (above zero) the one before.
/// - A guard on `null` or on a type is mutated in forms that keep the type
///   promotion the code after it relies on.
List<Mutation> findGuardMutants(CompilationUnit unit, String source) {
  final finder = _Finder(source);
  unit.accept(finder);
  return inSourceOrder(finder.mutants);
}
