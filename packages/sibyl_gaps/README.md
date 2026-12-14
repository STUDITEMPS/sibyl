# sibyl_gaps

[![pub package](https://img.shields.io/pub/v/sibyl_gaps.svg)](https://pub.dev/packages/sibyl_gaps)
[![CI](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml/badge.svg)](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](https://github.com/STUDITEMPS/sibyl/blob/main/LICENSE)

Finds the code that oracles own but no law catches. It reads the `owns:`
lists of every `oracleProperty` and `oracleWidgetProperty` call under
`test/`, makes mutants in the owned ranges (with mutators ported from
[dart_mutant](https://pub.dev/packages/dart_mutant) 0.2.2), and reports each one that no owner law catches as a gap.

It builds every mutant into the owned files behind a switch and judges them
all in one start of the test runner: the owner tests twice on unchanged code
first, then only the owner laws of each mutant, fail-fast, in a fresh
isolate (or in the root isolate, with the baseline re-checked after each
kill, for oracles that need the Flutter test binding).

## Install

```bash
dart pub add dev:sibyl_gaps
```

## Usage

```bash
dart run sibyl_gaps --package <dir> [--only <lib file>] [--gaps-of <report dir>] [--out <dir>] [--flutter-root <dir>]
```

For example, with `sibyl_gaps` as a dev dependency of your package
(`dart pub add dev:sibyl_gaps`), from the package directory:

```bash
dart run sibyl_gaps --package . --only lib/cart.dart --out /tmp/gaps
```

Each gap is one greppable line and a directive:

```text
sibyl_gaps: gap survived lib/cart.dart:L12:C5 <mutatorName> '<original>' -> '<replacement>' owners=cart.total
  Add a history that reaches line 12 and an observation the change alters, ...
```

`--out` (default: a fresh temp dir) receives `plan.json`, `mutation.json`,
`summary.md` and `gaps.json`. Pass `--gaps-of /tmp/gaps` to rerun only
the surviving mutants from that report. The report must come from this
package and contain mutant keys. The new report records the number of
prior gaps that matched the current code.

| Exit code | Meaning |
|---|---|
| 0 | Completed, no owned survivors |
| 1 | Owned survivors remain |
| 2 | Refused: `sibyl_gaps: refused: <cause>` and a `fix:` line |
| 3 | Internal error |

`owns:` must be a list of string literals at each call: `'lib/x.dart'`,
`'lib/x.dart#Name'` or `'lib/x.dart#Class.member'`. sibyl_gaps writes
the owned files in place for the run and puts them back after it (and at the
start of the next run, if one was killed). See the
[repository README](https://github.com/STUDITEMPS/sibyl#readme) for the full output and the timings.
