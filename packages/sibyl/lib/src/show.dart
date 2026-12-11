/// Renders [value] for messages: strings are quoted at every depth, so `1`
/// and `'1'` read differently.
String show(Object? value) {
  if (positionalFields(value) case final fields?) {
    final inner = fields.map(show).join(', ');
    return fields.length == 1 ? '($inner,)' : '($inner)';
  }
  return switch (value) {
    String() => "'${value.replaceAll("'", r"\'")}'",
    List<Object?>() => '[${value.map(show).join(', ')}]',
    Set<Object?>() => '{${value.map(show).join(', ')}}',
    Map<Object?, Object?>() =>
      '{${value.entries.map((e) => '${show(e.key)}: ${show(e.value)}').join(', ')}}',
    _ => '$value',
  };
}

/// The fields of a record that has only positional fields (up to eight), or
/// null for anything else.
///
/// Dart cannot enumerate record fields at run time, so records with named
/// fields, or more than eight positional ones, are compared with `==`.
List<Object?>? positionalFields(Object? value) => switch (value) {
  (final Object? a,) => [a],
  (final Object? a, final Object? b) => [a, b],
  (final Object? a, final Object? b, final Object? c) => [a, b, c],
  (final Object? a, final Object? b, final Object? c, final Object? d) => [
    a,
    b,
    c,
    d,
  ],
  (
    final Object? a,
    final Object? b,
    final Object? c,
    final Object? d,
    final Object? e,
  ) =>
    [a, b, c, d, e],
  (
    final Object? a,
    final Object? b,
    final Object? c,
    final Object? d,
    final Object? e,
    final Object? f,
  ) =>
    [a, b, c, d, e, f],
  (
    final Object? a,
    final Object? b,
    final Object? c,
    final Object? d,
    final Object? e,
    final Object? f,
    final Object? g,
  ) =>
    [a, b, c, d, e, f, g],
  (
    final Object? a,
    final Object? b,
    final Object? c,
    final Object? d,
    final Object? e,
    final Object? f,
    final Object? g,
    final Object? h,
  ) =>
    [a, b, c, d, e, f, g, h],
  _ => null,
};
