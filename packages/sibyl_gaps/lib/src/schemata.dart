import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/source/line_info.dart';

import 'package:sibyl_gaps/src/boundary_mutators.dart';
import 'package:sibyl_gaps/src/general_mutators.dart';
import 'package:sibyl_gaps/src/guard_mutators.dart';
import 'package:sibyl_gaps/src/mutation.dart';
import 'package:sibyl_gaps/src/syntax_mutators.dart';
import 'package:sibyl_gaps/src/time_mutators.dart';
import 'package:sibyl_gaps/src/untyped_mutators.dart';

/// The name of the top-level variable that picks the mutant at work.
const mutantSwitch = 'sibylGapsMutant';

/// One syntax mutant of a file, numbered in source order.
final class const SourceMutant({
  /// Unique within one run.
  required final int id,

  /// The mutator's name: `mutatorName` in the report.
  required final String mutator,

  /// The changed text: `[offset, end)` of the original source.
  required final int offset,
  required final int end,
  required final String replacement,
  final bool? forcedCondition,

  /// 1-based line and column of [offset].
  required final int line,
  required final int column,
}) {
  String applyTo(String source) =>
      source.replaceRange(offset, end, replacement);
}

/// The mutants of [source] that [keep] accepts, numbered from [firstId]:
/// the syntax mutants in source order, then the others (numbers, guards and
/// branches, members and returned values, dates and times, the general
/// operators) in source order, each program once. They are dart_mutant
/// 0.2.2's, ported, except that its two mutators that read types work from
/// names ([untypedMutants]), plus [boundaryMutants], [timeMutants] and
/// [generalMutants]; a mutant made from names that
/// does not compile is found by the compiler and reported as a compile
/// error. A mutant is kept when [keep] accepts the line it starts
/// on.
List<SourceMutant> fileMutants(
  String source, {
  required bool Function(int line) keep,
  int firstId = 0,
}) {
  final syntax = findSyntaxMutants(source);
  if (syntax.syntaxErrors) {
    return const [];
  }
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final typed = inSourceOrder([
    ...findGuardMutants(unit, source),
    ...untypedMutants(unit, source),
    ...boundaryMutants(unit, source),
    ...timeMutants(unit, source),
    ...generalMutants(unit, source),
  ]);
  final lines = LineInfo.fromContent(source);
  bool kept(Mutation mutant) =>
      keep(lines.getLocation(mutant.offset).lineNumber);
  // Only the kept mutants' programs: a whole file's would not fit in
  // memory for a large one.
  final syntaxKept = inSourceOrder(syntax.mutants).where(kept).toList();
  final programs = {for (final mutant in syntaxKept) mutant.applyTo(source)};
  final all = [
    ...syntaxKept,
    for (final mutant in typed)
      if (kept(mutant) && programs.add(mutant.applyTo(source))) mutant,
  ];
  var id = firstId;
  return [
    for (final mutant in all)
      if (lines.getLocation(mutant.offset) case final location)
        SourceMutant(
          id: id++,
          mutator: mutant.mutator,
          offset: mutant.offset,
          end: mutant.end,
          replacement: mutant.replacement,
          forcedCondition: mutant.forcedCondition,
          line: location.lineNumber,
          column: location.columnNumber,
        ),
  ];
}

/// A source with mutants built in: each function body that has mutants is
/// copied once per mutant into a local function, and [mutantSwitch] picks
/// which copy runs. `-1` runs the original code.
final class const Schemata({
  required final String source,

  /// The ids of the mutants that are built in, in source order.
  required final List<int> builtIn,

  /// Mutants that cannot be built in, with the reason.
  required final Map<int, String> notBuiltIn,

  /// Where the copy of each built-in mutant is in [source].
  required final Map<int, (int, int)> regions,

  /// Where each function's original code is in [source], with the ids of
  /// the mutants built into that function.
  required final List<((int, int), List<int>)> originals,
}) {
  /// The ids of the mutants whose code holds [offset] of [source]: the one
  /// mutant whose copy holds it, or every mutant of a function whose
  /// original code holds it. Empty when no function holds it.
  List<int> mutantsAt(int offset) {
    for (final MapEntry(key: id, value: (start, end)) in regions.entries) {
      if (offset >= start && offset < end) return [id];
    }
    for (final ((start, end), ids) in originals) {
      if (offset >= start && offset < end) return ids;
    }
    return const [];
  }
}

/// Builds [mutants] (of [source]) into [source], leaving out those in
/// [exclude]. See [Schemata].
///
/// A mutant is built in when it lies inside a function, method, getter,
/// setter, operator or constructor body. A mutant elsewhere (a field or
/// top-level initializer, a constructor initializer list, a default value,
/// an annotation) or in a `part of` file is listed in
/// [Schemata.notBuiltIn].
Schemata buildSchemata(
  String source,
  List<SourceMutant> mutants, {
  Set<int> exclude = const {},
}) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final notBuiltIn = <int, String>{};
  final active = [
    for (final mutant in mutants)
      if (!exclude.contains(mutant.id)) mutant,
  ];
  if (unit.directives.any((directive) => directive is PartOfDirective)) {
    return Schemata(
      source: source,
      builtIn: const [],
      notBuiltIn: {
        for (final mutant in active) mutant.id: 'the file is a part',
      },
      regions: const {},
      originals: const [],
    );
  }
  final bodies = _bodiesOf(unit);
  final byBody = <_Body, List<SourceMutant>>{};
  for (final mutant in active) {
    final body = bodies
        .where((b) => mutant.offset >= b.start && mutant.end <= b.end)
        .firstOrNull;
    if (body == null) {
      notBuiltIn[mutant.id] = 'not inside a function body';
    } else {
      (byBody[body] ??= []).add(mutant);
    }
  }
  final out = StringBuffer();
  final regions = <int, (int, int)>{};
  final originals = <((int, int), List<int>)>[];
  final builtIn = <int>[];
  var at = 0;
  for (final body in bodies) {
    final own = byBody[body];
    if (own == null) continue;
    out.write(source.substring(at, body.replaceStart));
    _writeBody(out, source, body, own, regions, originals);
    builtIn.addAll([for (final mutant in own) mutant.id]);
    at = body.replaceEnd;
  }
  out
    ..write(source.substring(at))
    ..write(
      '\n\n// Written by sibyl_gaps; the file is put back after the '
      'run.\nint $mutantSwitch = -1;\n'
      'Set<int>? sibylGapsReached;\n'
      'bool sibylGapsCondition(int id, bool forced, bool actual) {\n'
      '  if (actual != forced) sibylGapsReached?.add(~id);\n'
      '  return actual;\n'
      '}\n',
    );
  builtIn.sort();
  return Schemata(
    source: out.toString(),
    builtIn: builtIn,
    notBuiltIn: notBuiltIn,
    regions: regions,
    originals: originals,
  );
}

enum _Shape() {
  value,
  statement,
  generator,
}

final class _Body({
  required final FunctionBody node,
  required final _Shape shape,

  /// The text of the declared return type for a local copy, or `dynamic`.
  required final String returnType,

  /// A setter, a non-factory constructor or a `void` function: its copies
  /// are called as statements.
  required final bool isSetterLike,
}) {
  /// The text this body's mutants must lie in.
  int get start => switch (node) {
    BlockFunctionBody(:final block) => block.offset,
    ExpressionFunctionBody(:final expression) => expression.offset,
    _ => node.offset,
  };

  int get end => switch (node) {
    BlockFunctionBody(:final block) => block.end,
    ExpressionFunctionBody(:final expression) => expression.end,
    _ => node.end,
  };

  /// The text this body replaces: the block, or `=> expression;`.
  int get replaceStart => switch (node) {
    BlockFunctionBody(:final block) => block.offset,
    ExpressionFunctionBody(:final functionDefinition) =>
      functionDefinition.offset,
    _ => node.offset,
  };

  int get replaceEnd => node.end;

  String get modifier {
    final keyword = node.keyword?.lexeme;
    if (keyword == null) return '';
    return node.star == null ? '$keyword ' : '$keyword* ';
  }
}

List<_Body> _bodiesOf(CompilationUnit unit) {
  final bodies = <_Body>[];
  void add(
    FunctionBody body, {
    required TypeAnnotation? returnType,
    required bool setterLike,
    bool factory = false,
  }) {
    if (body is! BlockFunctionBody && body is! ExpressionFunctionBody) return;
    final type = returnType?.toSource();
    final isVoid = type == 'void';
    bodies.add(
      _Body(
        node: body,
        shape: body.isGenerator
            ? _Shape.generator
            : (setterLike || isVoid)
            ? _Shape.statement
            : _Shape.value,
        returnType: factory ? 'dynamic' : (type ?? 'dynamic'),
        isSetterLike: setterLike || isVoid,
      ),
    );
  }

  for (final declaration in unit.declarations) {
    switch (declaration) {
      case FunctionDeclaration(:final functionExpression, :final returnType):
        add(
          functionExpression.body,
          returnType: returnType,
          setterLike: declaration.isSetter,
        );
      case ClassDeclaration(:final body):
        _members(body.members, add);
      case MixinDeclaration(:final body):
        _members(body.members, add);
      case EnumDeclaration(:final body):
        _members(body.members, add);
      case ExtensionDeclaration(:final body):
        _members(body.members, add);
      case ExtensionTypeDeclaration(:final body):
        _members(body.members, add);
      default:
    }
  }
  bodies.sort((a, b) => a.replaceStart - b.replaceStart);
  return bodies;
}

void _members(
  List<ClassMember> members,
  void Function(
    FunctionBody body, {
    required TypeAnnotation? returnType,
    required bool setterLike,
    bool factory,
  })
  add,
) {
  for (final member in members) {
    switch (member) {
      case MethodDeclaration(:final body, :final returnType):
        add(body, returnType: returnType, setterLike: member.isSetter);
      case ConstructorDeclaration(:final body, :final factoryKeyword):
        add(
          body,
          returnType: null,
          setterLike: factoryKeyword == null,
          factory: factoryKeyword != null,
        );
      default:
    }
  }
}

void _writeBody(
  StringBuffer out,
  String source,
  _Body body,
  List<SourceMutant> mutants,
  Map<int, (int, int)> regions,
  List<((int, int), List<int>)> originals,
) {
  final node = body.node;
  final ids = [for (final mutant in mutants) mutant.id];
  // One hit covers all the copies of this function. The driver records
  // hits only on unchanged code, while the baseline is running.
  out.write('{\n  sibylGapsReached?.add(${ids.first});\n');
  for (final mutant in mutants) {
    final start = out.length;
    if (node is ExpressionFunctionBody) {
      final expression = _mutated(source, node.expression, mutant);
      out.write(
        body.isSetterLike
            ? '  if ($mutantSwitch == ${mutant.id}) { $expression; return; }\n'
            : '  if ($mutantSwitch == ${mutant.id}) return $expression;\n',
      );
    } else {
      final block = _mutated(source, (node as BlockFunctionBody).block, mutant);
      final name = '\$sibylGaps${mutant.id}';
      final declared = body.isSetterLike && body.shape != _Shape.generator
          ? 'void'
          : body.returnType;
      final call = switch (body.shape) {
        _Shape.value => 'return $name();',
        _Shape.statement => '$name(); return;',
        _Shape.generator => 'yield* $name(); return;',
      };
      out.write(
        '  if ($mutantSwitch == ${mutant.id}) {\n'
        '    $declared $name() ${body.modifier}$block\n'
        '    $call\n'
        '  }\n',
      );
    }
    regions[mutant.id] = (start, out.length);
  }
  final start = out.length;
  final original = _instrument(source, body, mutants);
  if (node is ExpressionFunctionBody) {
    out.write(body.isSetterLike ? '  $original;\n' : '  return $original;\n');
  } else {
    out.write('  $original\n');
  }
  originals.add(((start, out.length), ids));
  out.write('}');
}

/// Wrap only the original conditions. The wrappers evaluate the condition
/// once, recording ~id (negative, separate from body hits) when forcing it
/// would change the result. Insert at both ends so nested probes compose.
String _instrument(String source, _Body body, List<SourceMutant> mutants) {
  final inserts = <int, StringBuffer>{};
  for (final mutant in mutants) {
    final forced = mutant.forcedCondition;
    if (forced == null) continue;
    (inserts[mutant.offset] ??= StringBuffer()).write(
      'sibylGapsCondition(${mutant.id}, $forced, (',
    );
    (inserts[mutant.end] ??= StringBuffer()).write('))');
  }
  final out = StringBuffer();
  var at = body.start;
  for (final offset in inserts.keys.toList()..sort()) {
    out
      ..write(source.substring(at, offset))
      ..write(inserts[offset]);
    at = offset;
  }
  out.write(source.substring(at, body.end));
  return out.toString();
}

/// The text of [node] in [source] with [mutant] applied.
String _mutated(String source, AstNode node, SourceMutant mutant) =>
    source.substring(node.offset, mutant.offset) +
    mutant.replacement +
    source.substring(mutant.end, node.end);

/// A compile error as the Dart and Flutter tools print it:
/// `<path>:<line>:<column>: Error: …`, which `dart test` indents.
final compileErrorLine = RegExp(
  r'^[ \t]*(\S+\.dart):(\d+):(\d+): Error:',
  multiLine: true,
);

/// The mutants that the compile errors in [output] lie in, for the file
/// [isFile] recognizes by the path the compiler printed: [own] when an
/// error is in a mutant's copy, [functions] for every mutant of a function
/// whose original code holds an error.
({Set<int> own, Set<int> functions}) compileErrorsIn(
  String output,
  Schemata built,
  bool Function(String path) isFile,
) {
  final own = <int>{};
  final functions = <int>{};
  final lines = LineInfo.fromContent(built.source);
  for (final match in compileErrorLine.allMatches(output)) {
    if (!isFile(match.group(1)!.replaceAll(r'\', '/'))) continue;
    final line = int.parse(match.group(2)!);
    if (line > lines.lineCount) continue;
    final offset =
        lines.getOffsetOfLine(line - 1) + int.parse(match.group(3)!) - 1;
    final ids = built.mutantsAt(offset);
    final region = ids.length == 1 ? built.regions[ids.single] : null;
    if (region != null && offset >= region.$1 && offset < region.$2) {
      own.add(ids.single);
    } else {
      functions.addAll(ids);
    }
  }
  return (own: own, functions: functions);
}
