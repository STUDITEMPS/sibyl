import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'package:sibyl_gaps/src/mutation.dart';

/// The mutator name of [boundaryMutants].
const dateTimeBoundary = 'DateTimeBoundary';

/// Moves the boundary of each point-in-time comparison by one instant, the
/// way `<` ↔ `<=` does for numbers (EqualityOperator), made from names:
///
/// - `a.isBefore(b)` (a < b) → `(!a.isAfter(b))` (a ≤ b), and
///   `a.isAfter(b)` → `(!a.isBefore(b))`. Under a `!` that already makes
///   the test inclusive, the same change makes it strict.
/// - `a?.isBefore(b)` → `(a?.isAfter(b) == false)`: still `false`, not
///   `true`, when `a` is `null`.
/// - `a.isBefore(b) || a.isAtSameMomentAs(b)` (a ≤ b) → `a.isBefore(b)`
///   (a < b), in either order and for `isAfter` too. Its `isBefore` is then
///   not made inclusive: that would change nothing.
///
/// Any receiver with these members is mutated; one whose type lacks the
/// counterpart is refused by the compiler.
List<Mutation> boundaryMutants(CompilationUnit unit, String source) {
  final finder = _Finder(source);
  unit.accept(finder);
  return inSourceOrder(finder.mutants);
}

const _counterpart = {'isBefore': 'isAfter', 'isAfter': 'isBefore'};

class _Finder(final String source) extends RecursiveAstVisitor<void> {
  final mutants = <Mutation>[];

  /// The comparisons that are one half of an inclusive `||`.
  final _inclusive = <MethodInvocation>{};

  String _text(AstNode node) => source.substring(node.offset, node.end);

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitAssertStatement(AssertStatement node) {}

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (node.operator.lexeme == '||') {
      final left = node.leftOperand.unParenthesized;
      final right = node.rightOperand.unParenthesized;
      for (final (strict, same) in [(left, right), (right, left)]) {
        if (strict is MethodInvocation &&
            same is MethodInvocation &&
            _counterpart.containsKey(strict.methodName.name) &&
            same.methodName.name == 'isAtSameMomentAs' &&
            _sameOperands(strict, same)) {
          mutants.add(
            Mutation(dateTimeBoundary, node.offset, node.end, _text(strict)),
          );
          _inclusive.add(strict);
        }
      }
    }
    super.visitBinaryExpression(node);
  }

  bool _sameOperands(MethodInvocation a, MethodInvocation b) {
    final ta = a.target;
    final tb = b.target;
    final sameTarget = ta == null
        ? tb == null
        : tb != null && _text(ta) == _text(tb);
    return sameTarget &&
        a.operator?.lexeme == b.operator?.lexeme &&
        _text(a.argumentList) == _text(b.argumentList);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final other = _counterpart[node.methodName.name];
    if (other != null &&
        !node.isCascaded &&
        node.argumentList.arguments.length == 1 &&
        !_inclusive.contains(node)) {
      final target = node.target;
      final receiver = target == null
          ? ''
          : '${_text(target)}${node.operator!.lexeme}';
      final flipped = '$receiver$other${_text(node.argumentList)}';
      mutants.add(
        Mutation(
          dateTimeBoundary,
          node.offset,
          node.end,
          node.operator?.lexeme == '?.' ? '($flipped == false)' : '(!$flipped)',
        ),
      );
    }
    super.visitMethodInvocation(node);
  }
}
