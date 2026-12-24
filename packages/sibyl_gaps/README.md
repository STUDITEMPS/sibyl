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
first, then batches of reaching owner tests, fail-fast, in fresh
isolates (or in the root isolate, with the baseline re-checked after each
kill, for oracles that need the Flutter test binding).

## Install

```bash
dart pub add dev:sibyl_gaps
```

## Usage

```bash
dart run sibyl_gaps --package <dir> [--only <lib file>] [--no-mutants] [--gaps-of <report dir>] [--out <dir>] [--flutter-root <dir>]
```

For example, with `sibyl_gaps` as a dev dependency of your package
(`dart pub add dev:sibyl_gaps`), from the package directory:

```bash
dart run sibyl_gaps --package . --only lib/cart.dart --out /tmp/gaps
```

Without a filter, the baseline runs all oracles. `--only` selects the owners
of one file, even if it has no mutable code. A `--gaps-of` rerun checks
only owners of matching mutants.

Use `--no-mutants` to run the selected oracles once on unchanged code. It
ignores `--gaps-of`, skips mutation coverage and marks `gaps.json` with
`"noMutants": true`. A later `--gaps-of` refuses that report.

Each gap is one greppable line and a directive:

```text
sibyl_gaps: gap survived lib/cart.dart:L12:C5 <mutatorName> '<original>' -> '<replacement>' owners=cart.total
  Add a history that reaches line 12 and an observation the change alters, ...
```

`--out` (default: a fresh temp dir) receives `plan.json`, `mutation.json`,
`summary.md` and `gaps.json`. Pass `--gaps-of /tmp/gaps` to rerun only
the survivors and timeout gaps from that report. The report must come from this
package and contain mutant keys. The new report records the number of
prior gaps that matched the current code.

| Exit code | Meaning |
|---|---|
| 0 | Completed, no owned gaps |
| 1 | Owned survivors or timeout gaps remain |
| 2 | Refused: `sibyl_gaps: refused: <cause>` and a `fix:` line |
| 3 | Internal error |

`owns:` must be a list of string literals at each call: `'lib/x.dart'`,
`'lib/x.dart#Name'` or `'lib/x.dart#Class.member'`. sibyl_gaps writes
the owned files in place for the run and puts them back after it (and at the
start of the next run, if one was killed). See the
[repository README](https://github.com/STUDITEMPS/sibyl#readme) for the full output and the timings.

## How mutants are judged

The baseline records which tests enter each mutated function. For each
owner file, the driver selects those tests and runs examples first, then
generated campaigns, then determinism checks. Calibrations check the oracle
itself and run only on unchanged code. Shared setup or file initialization
can make every owner test relevant. For parts and initializers without an
instrumented function, all non-calibration owner tests are eligible.

When a mutant forces a condition to true or false, each kind of test starts
with a separate batch for inputs that gave the opposite result in either
baseline run. Other reaching tests still run if the mutant survives.
The driver probes ordering comparisons, method calls and member reads
where Dart allows a runtime check. Other conditions, including equality
tests, type guards, boolean aliases and constants in patterns or parameter
defaults, keep the usual order.

Within each group, faster tests go into earlier batches. Coarse timing buckets keep
fast suites stable. Each batch runs in file order. A failure counts only
when the same batch passes on unchanged code. If a batch fails on its own,
the driver retries with all non-calibration owner tests in file order and
the time left on the same budget. A generated campaign stops
judging at its first failure and skips shrinking in a mutant copy.

Each mutant gets 10 seconds across its batches, excluding compilation and
clean checks. A `gap timeout` fails the check with exit 1. The report
counts distinct reaching tests completed out of the total, including those
that finished in the interrupted batch. Use the replay
command in `summary.md` to time the pending test on unchanged code. Try an
earlier example, a generator that reaches the code sooner, or a check that
rejects the change. Rerun with `--gaps-of` to verify the fix.

## Background checks

```sh
dart run sibyl_gaps start --package . --only lib/cart.dart
dart run sibyl_gaps watch --log <path>
dart run sibyl_gaps stop --log <path>
```

`start` prints a process ID and a unique log path. Pass that path to
`watch` to wait for new gaps, failures or `done exit=<code>`. Repeat
until you see `done`. The number on that line is the check's exit code.
A live gap is provisional because the baseline may still fail. Use the
final report from a completed check (exit 0 or 1) for coverage.
The watcher exits 0 for events and 1 if the process died without writing
`done`. Read the log for directives and the report directory. To reread
from a line and reset the cursor, pass `--from-line <n>` (one-based).

Use `stop` only to cancel a run. It waits for the worker to finish cleanup.
A cancelled check reports exit 130. Both commands accept `--pid <n>` as an
extra check against the log. Only one CLI check can use a package at a time.
