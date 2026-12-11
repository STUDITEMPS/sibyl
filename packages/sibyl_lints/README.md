# sibyl_lints

[![pub package](https://img.shields.io/pub/v/sibyl_lints.svg)](https://pub.dev/packages/sibyl_lints)
[![CI](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml/badge.svg)](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](https://github.com/STUDITEMPS/sibyl/blob/main/LICENSE)

An analyzer plugin with one rule, `pure_model`: oracle models and checks must
be pure. It flags `DateTime.now`, `DateTime.timestamp`, `Random`, `Timer`,
`Stopwatch` and `clock.now` written inline in the `model:` and `check:`
arguments of `oracleProperty` (package:sibyl) and `oracleWidgetProperty`
(package:sibyl_flutter). Matching uses resolved elements, so import
prefixes work and look-alikes from other libraries are not flagged.

## Usage

No `pub add` needed: the analysis server fetches the plugin. Add it to the
top-level `plugins:` section of the root `analysis_options.yaml` (plugins need Dart 3.10 or later; this one needs
3.13):

```yaml
plugins:
  sibyl_lints:
    version: ^0.1.0
    diagnostics:
      pure_model: true
```

Then `dart analyze` reports, for
`model: (h) => DateTime.now()`:

```text
info - test/oracle/x_test.dart:15:25 - Oracle models and checks must be pure; 'DateTime.now' is not. Derive the value from the history instead. - pure_model
```

## Limits

- A `model:` that names a function declared elsewhere, or calls a helper,
  is not followed.
- A `Random` or `Stopwatch` created outside the argument and captured is not
  flagged; only its construction is.
- `Clock` readers other than `now` (such as `clock.agoBy`) are not flagged.

Review covers these, and model independence.
