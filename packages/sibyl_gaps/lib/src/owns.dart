import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:path/path.dart' as p;

import 'package:sibyl_gaps/src/errors.dart';

/// The functions whose `id:` and `owns:` arguments declare an oracle.
const oracleFunctions = {'oracleProperty', 'oracleWidgetProperty'};

/// One oracle declaration as written in a test file.
final class const OracleOwns({
  required final String id,

  /// Relative to the package, with `/`.
  required final String testFile,

  /// The 1-based line of the call.
  required final int line,

  /// The `owns:` entries, as written.
  required final List<String> owns,
});

/// The oracles that [source], the test file [testFile], declares.
///
/// Throws a [Refusal] for an `id:` or `owns:` that is not literal.
List<OracleOwns> scanOwns(String testFile, String source) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final calls = _OracleCalls();
  parsed.unit.accept(calls);
  return [
    for (final call in calls.found)
      _readCall(
        testFile,
        parsed.lineInfo.getLocation(call.offset).lineNumber,
        call,
      ),
  ];
}

/// `warning: <id> owns nothing` for each oracle with an empty `owns:`, and
/// `warning: <id> is declared in <a> and <b>` for an id that more than one
/// test file declares (a scratch copy of an oracle is an owner test too).
List<String> ownsWarnings(List<OracleOwns> oracles) {
  final files = <String, Set<String>>{};
  for (final oracle in oracles) {
    (files[oracle.id] ??= {}).add(oracle.testFile);
  }
  return [
    for (final oracle in oracles)
      if (oracle.owns.isEmpty) 'warning: ${oracle.id} owns nothing',
    for (final MapEntry(key: id, value: declaredIn) in files.entries)
      if (declaredIn.length > 1)
        'warning: $id is declared in ${(declaredIn.toList()..sort()).join(' and ')}; each of them is an owner test',
  ];
}

class _OracleCalls() extends RecursiveAstVisitor<void> {
  final found = <MethodInvocation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (oracleFunctions.contains(node.methodName.name)) {
      found.add(node);
    }
    super.visitMethodInvocation(node);
  }
}

OracleOwns _readCall(String testFile, int line, MethodInvocation call) {
  final at = '$testFile:$line';
  final named = {
    for (final argument in call.argumentList.arguments)
      if (argument case NamedArgument(:final name, :final argumentExpression))
        name.lexeme: argumentExpression,
  };
  final idValue = switch (named['id']) {
    StringLiteral(:final stringValue?) => stringValue,
    _ => null,
  };
  if (idValue == null) {
    throw Refusal(
      '$at: ${call.methodName.name} has an id: that is not a string literal',
      fix: "write the id as a string literal, e.g. id: 'stack-capacity'",
    );
  }
  final owns = switch (named['owns']) {
    ListLiteral(:final elements) => [
      for (final element in elements)
        if (element case StringLiteral(:final stringValue?))
          stringValue
        else
          null,
    ],
    _ => null,
  };
  if (owns == null || owns.contains(null)) {
    throw Refusal(
      "$at: oracle '$idValue' has an owns: that is not a list of string "
      'literals',
      fix:
          "write owns: as a list of string literals, e.g. owns: const "
          "['lib/x.dart#Name']",
    );
  }
  return OracleOwns(
    id: idValue,
    testFile: testFile,
    line: line,
    owns: owns.nonNulls.toList(),
  );
}

/// 1-based, inclusive lines.
final class const LineRange(final int start, final int end) {
  bool contains(int line) => start <= line && line <= end;

  @override
  bool operator ==(Object other) =>
      other is LineRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'L$start-L$end';
}

/// What one `owns:` entry of one oracle claims: [lines] of [file], or the
/// whole file when [lines] is `null`.
final class const OwnedRange({
  /// The id of the oracle that owns it.
  required final String id,

  /// The test file that declares that oracle.
  required final String testFile,

  /// Relative to the package, with `/`.
  required final String file,
  final LineRange? lines,
}) {
  bool contains(String file, int line) =>
      file == this.file && (lines?.contains(line) ?? true);
}

/// The owned ranges of [oracles]. [readFile] returns the content of a file
/// of the package, by its path relative to the package, or `null` when there
/// is no such file.
///
/// Throws a [Refusal] for an entry that names a file that is not there, or a
/// declaration that the file does not have.
List<OwnedRange> ownedRanges(
  List<OracleOwns> oracles,
  String? Function(String path) readFile, {
  bool Function(String path)? isDirectory,
}) {
  final ranges = <OwnedRange>[];
  for (final oracle in oracles) {
    final at = '${oracle.testFile}:${oracle.line}';
    for (final entry in oracle.owns) {
      final hash = entry.indexOf('#');
      final rawFile = hash < 0 ? entry : entry.substring(0, hash);
      final symbol = hash < 0 ? null : entry.substring(hash + 1);
      final file = p.posix.normalize(rawFile);
      if (_isInPackage(file) && (isDirectory?.call(file) ?? false)) {
        throw Refusal(
          "$at: oracle '${oracle.id}' owns '$entry', which names a directory",
          fix: "name a Dart file, e.g. 'lib/x.dart'",
        );
      }
      final source = _isInPackage(file) && file.endsWith('.dart')
          ? readFile(file)
          : null;
      if (source == null) {
        throw Refusal(
          "$at: oracle '${oracle.id}' owns '$entry', but there is no Dart "
          'file $rawFile in the package',
          fix:
              'name a .dart file of the package, relative to its root, '
              "e.g. 'lib/x.dart'",
        );
      }
      if (symbol == null) {
        ranges.add(
          OwnedRange(id: oracle.id, testFile: oracle.testFile, file: file),
        );
        continue;
      }
      final lines = declarationLines(source, symbol);
      if (lines.isEmpty) {
        throw Refusal(
          "$at: oracle '${oracle.id}' owns '$entry', but $file declares no "
          '$symbol',
          fix:
              "name a declaration of $file: '$file#Name' or "
              "'$file#Class.member'",
        );
      }
      for (final range in lines) {
        ranges.add(
          OwnedRange(
            id: oracle.id,
            testFile: oracle.testFile,
            file: file,
            lines: range,
          ),
        );
      }
    }
  }
  return ranges;
}

bool _isInPackage(String path) =>
    !p.posix.isAbsolute(path) && path != '.' && !path.startsWith('..');

/// The lines of the declarations that [symbol] names in [source]: a
/// top-level `Name`, or a `Class.member` of a class, mixin, enum, extension
/// or extension type. A getter and its setter are two ranges. Empty when
/// there is none.
List<LineRange> declarationLines(String source, String symbol) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final parts = symbol.split('.');
  final nodes = switch (parts) {
    [final name] => [
      for (final declaration in parsed.unit.declarations)
        ..._topLevel(declaration, name),
    ],
    [final container, final member] => [
      for (final declaration in parsed.unit.declarations)
        if (_typeName(declaration) == container)
          for (final classMember in _members(declaration))
            if (_memberNames(classMember).contains(member)) classMember,
    ],
    _ => const <AstNode>[],
  };
  return [for (final node in nodes) _lines(parsed.lineInfo, node)];
}

LineRange _lines(LineInfo info, AstNode node) => LineRange(
  info.getLocation(node.offset).lineNumber,
  info.getLocation(node.end).lineNumber,
);

List<AstNode> _topLevel(CompilationUnitMember declaration, String name) {
  if (declaration is TopLevelVariableDeclaration) {
    return [
      for (final variable in declaration.variables.variables)
        if (variable.name.lexeme == name) variable,
    ];
  }
  final declared = _typeName(declaration) ?? _plainName(declaration);
  return declared == name ? [declaration] : const [];
}

String? _typeName(CompilationUnitMember declaration) => switch (declaration) {
  ClassDeclaration(:final namePart) => namePart.typeName.lexeme,
  EnumDeclaration(:final namePart) => namePart.typeName.lexeme,
  ExtensionTypeDeclaration(:final namePart) => namePart.typeName.lexeme,
  MixinDeclaration(:final name) => name.lexeme,
  ExtensionDeclaration(:final name?) => name.lexeme,
  _ => null,
};

String? _plainName(CompilationUnitMember declaration) => switch (declaration) {
  FunctionDeclaration(:final name) => name.lexeme,
  TypeAlias(:final name) => name.lexeme,
  _ => null,
};

List<ClassMember> _members(CompilationUnitMember declaration) =>
    switch (declaration) {
      ClassDeclaration(:final body) => body.members,
      EnumDeclaration(:final body) => body.members,
      ExtensionTypeDeclaration(:final body) => body.members,
      MixinDeclaration(:final body) => body.members,
      ExtensionDeclaration(:final body) => body.members,
      _ => const [],
    };

/// The names a member answers to: a method, getter, setter or operator by
/// its name, each field of a field declaration, a named constructor by its
/// name and the unnamed one as `new`.
List<String> _memberNames(ClassMember member) => switch (member) {
  MethodDeclaration(:final name) => [name.lexeme],
  FieldDeclaration(:final fields) => [
    for (final variable in fields.variables) variable.name.lexeme,
  ],
  ConstructorDeclaration(:final name) => [name?.lexeme ?? 'new'],
  _ => const [],
};
