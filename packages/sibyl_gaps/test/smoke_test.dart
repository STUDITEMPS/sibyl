import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:test/test.dart';

void main() {
  test('parseString finds a top-level function', () {
    final unit = parseString(content: 'int answer() => 42;').unit;
    final names = unit.declarations.whereType<FunctionDeclaration>().map(
      (d) => d.name.lexeme,
    );
    expect(names, ['answer']);
  });
}
