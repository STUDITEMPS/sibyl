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

/// One change to a source: the text from [offset] to [end] (exclusive, in
/// UTF-16 code units) becomes [replacement].
final class const Mutation(
  /// The name of the mutator: `mutatorName` in the report.
  final String mutator,
  final int offset,
  final int end,
  final String replacement, {

  /// Only for conditions safe to wrap in a runtime probe.
  final bool? forcedCondition,
}) {
  /// [source] with this change applied.
  String applyTo(String source) =>
      source.replaceRange(offset, end, replacement);
}

/// The syntax mutants of a Dart file, in the order of the source.
final class const MutationSet({
  required final List<Mutation> mutants,

  /// True when the file cannot be read as Dart. [mutants] is then empty.
  required final bool syntaxErrors,
});

/// [mutants] in the order of the source. Mutants at the same place keep the
/// order they were found in.
List<Mutation> inSourceOrder(List<Mutation> mutants) {
  final indexed = mutants.indexed.toList()
    ..sort((a, b) {
      final byOffset = a.$2.offset - b.$2.offset;
      return byOffset != 0 ? byOffset : a.$1 - b.$1;
    });
  return [for (final (_, mutant) in indexed) mutant];
}
