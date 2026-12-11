# sibyl_lints example

Enable the plugin in the root `analysis_options.yaml`:

```yaml
plugins:
  sibyl_lints:
    version: ^0.1.0
    diagnostics:
      pure_model: true
```

An oracle whose model reads the clock:

```dart
oracleProperty<Ops, DateTime>(
  id: 'session.expiry',
  model: (ops) => DateTime.now().add(const Duration(hours: 1)),
  // law, owns, driver, check ...
);
```

`dart analyze` then reports:

```text
info - test/session_test.dart:3:19 - Oracle models and checks must be pure; 'DateTime.now' is not. Derive the value from the history instead. - pure_model
```

Derive the value from the history instead, for example from a start time
the history carries.
