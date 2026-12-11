import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'package:sibyl_gaps/src/mutation.dart';

/// The member tables of dart_mutant 0.2.2 (`num`, `String`, `Iterable`, `Map`,
/// `DateTime`, `Duration`), merged by name. `null`: the call is taken away
/// and the receiver stays.
const _members = <String, List<String?>>{
  'ceil': ['floor'],
  'floor': ['ceil'],
  'round': ['floor', 'ceil'],
  'truncate': ['round'],
  'toInt': ['round'],
  'ceilToDouble': ['floorToDouble'],
  'floorToDouble': ['ceilToDouble'],
  'roundToDouble': ['floorToDouble'],
  'abs': [null],
  'clamp': [null],
  'isEven': ['isOdd'],
  'isOdd': ['isEven'],
  'startsWith': ['endsWith'],
  'endsWith': ['startsWith'],
  'toUpperCase': ['toLowerCase'],
  'toLowerCase': ['toUpperCase'],
  'trim': [null],
  'trimLeft': ['trimRight'],
  'trimRight': ['trimLeft'],
  'padLeft': ['padRight'],
  'padRight': ['padLeft'],
  'indexOf': ['lastIndexOf'],
  'lastIndexOf': ['indexOf'],
  'isEmpty': ['isNotEmpty'],
  'isNotEmpty': ['isEmpty'],
  'first': ['last'],
  'last': ['first'],
  'firstOrNull': ['lastOrNull'],
  'lastOrNull': ['firstOrNull'],
  'firstWhere': ['lastWhere'],
  'lastWhere': ['firstWhere'],
  'any': ['every'],
  'every': ['any'],
  'where': [null],
  'reversed': [null],
  'take': ['skip'],
  'skip': ['take'],
  'takeWhile': ['skipWhile'],
  'skipWhile': ['takeWhile'],
  'containsKey': ['containsValue'],
  'containsValue': ['containsKey'],
  'isBefore': ['isAfter'],
  'isAfter': ['isBefore'],
  'add': ['subtract'],
  'subtract': ['add'],
  'toUtc': ['toLocal'],
  'toLocal': ['toUtc'],
  'inDays': ['inHours'],
  'inHours': ['inMinutes'],
  'inMinutes': ['inSeconds'],
  'inSeconds': ['inMilliseconds'],
  'inMilliseconds': ['inMicroseconds'],
};

/// The members that are taken away and are getters: the others are only
/// taken away where they are called.
const _removedGetters = {'reversed'};

const _math = {'min': 'max', 'max': 'min'};

/// The two mutators of dart_mutant 0.2.2 that read types, made from names:
///
/// - `MethodExpression`: a member of the tables exchanged for its
///   counterpart (or taken away) on any receiver, and `min`/`max` of
///   `dart:math` swapped. dart_mutant keeps to the receiver types of the
///   tables, from resolved types; a mutant on another type that does not compile is found by the
///   compiler.
/// - `ReturnValue`: in a function whose declared return type ends in `?`
///   (inside `Future<…>` for an `async` one), a returned value becomes
///   `null`, and `null` becomes `false`, `0`, `0.0` or `'mutated'` for
///   `bool`, `int`/`num`, `double` and `String`.
List<Mutation> untypedMutants(CompilationUnit unit, String source) {
  final mathPrefixes = {
    for (final directive in unit.directives)
      if (directive is ImportDirective &&
          directive.uri.stringValue == 'dart:math')
        directive.prefix?.name,
  };
  final prefixes = {
    for (final directive in unit.directives)
      if (directive is ImportDirective) ?directive.prefix?.name,
  };
  final finder = _Finder(source, mathPrefixes, prefixes);
  unit.accept(finder);
  return finder.mutants;
}

class _Finder(
  final String source,

  /// The prefixes `dart:math` is imported with; `null` for no prefix.
  final Set<String?> mathPrefixes,

  /// Every import prefix: `prefix.name` has no receiver.
  final Set<String> importPrefixes,
) extends RecursiveAstVisitor<void> {
  final mutants = <Mutation>[];

  void _node(AstNode node, String replacement) => mutants.add(
    Mutation('MethodExpression', node.offset, node.end, replacement),
  );

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitAssertStatement(AssertStatement node) {}

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  void _member(
    Expression whole,
    Expression? target,
    SimpleIdentifier name, {
    required bool called,
  }) {
    if (target == null) return;
    final replacements = _members[name.name];
    if (replacements == null) return;
    for (final replacement in replacements) {
      if (replacement != null) {
        _node(name, replacement);
      } else if (called != _removedGetters.contains(name.name)) {
        mutants.add(Mutation('MethodExpression', target.end, whole.end, ''));
      }
    }
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (!node.isCascaded) {
      _member(node, node.realTarget, node.methodName, called: true);
    }
    final swap = _math[node.methodName.name];
    final target = node.target;
    final prefix = target is SimpleIdentifier ? target.name : null;
    if (swap != null &&
        (target == null || target is SimpleIdentifier) &&
        mathPrefixes.contains(prefix)) {
      _node(node.methodName, swap);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (!node.isCascaded) {
      _member(node, node.realTarget, node.propertyName, called: false);
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    // An import prefix is no receiver, and a capitalized name is most often
    // a class (`Duration.zero`).
    final name = node.prefix.name;
    if (!importPrefixes.contains(name) && name[0].toLowerCase() == name[0]) {
      _member(node, node.prefix, node.identifier, called: false);
    }
  }

  // ---- ReturnValue ------------------------------------------------------

  /// The declared return type of the declaration [body] belongs to, as
  /// text, or `null` (a closure, or no declared type).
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
    var text = type?.toSource();
    if (text == null) return null;
    if (body.isAsynchronous) {
      final inner = RegExp(r'^(?:Future|FutureOr)<(.*)>$').firstMatch(text);
      if (inner == null) return null;
      text = inner.group(1)!;
    }
    return text;
  }

  void _returned(Expression value) {
    final body = value.thisOrAncestorOfType<FunctionBody>();
    if (body == null || body.isGenerator) return;
    // A closure has no declared return type: [_declared] leaves it out.
    final type = _declared(body);
    if (type == null || !type.endsWith('?') || type == 'dynamic') return;
    if (value is! NullLiteral) {
      mutants.add(Mutation('ReturnValue', value.offset, value.end, 'null'));
      return;
    }
    final other = switch (type.substring(0, type.length - 1)) {
      'bool' => 'false',
      'int' || 'num' => '0',
      'double' => '0.0',
      'String' => "'mutated'",
      _ => null,
    };
    if (other != null) {
      mutants.add(Mutation('ReturnValue', value.offset, value.end, other));
    }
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
}
