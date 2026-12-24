# sibyl

[![pub package](https://img.shields.io/pub/v/sibyl.svg)](https://pub.dev/packages/sibyl)
[![CI](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml/badge.svg)](https://github.com/STUDITEMPS/sibyl/actions/workflows/dart_packages.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](LICENSE)

sibyl brings the method of [TanStack Oracles](https://tanstack.com/blog/introducing-tanstack-oracles)
to Dart and Flutter. A behaviour rule becomes a **law**. Histories exercise the
law, an independent **model** predicts the outcome, a **driver** runs production
and records observations, and a **check** returns a verdict. A **gap finder**
then mutates the code each oracle owns and reports every change that no law
catches.

- **Laws, not examples.** hegel generates histories for each law and shrinks
  every failure to the smallest one.
- **Failures you can rerun.** Every campaign prints its seed and a one-line
  replay command.
- **Checks that are checked.** Calibrations prove a check rejects a wrong
  answer for the right reason.
- **Gaps made visible.** `sibyl_gaps` lists every change to owned code that no
  law catches, in seconds rather than minutes.

| Package | Contents |
|---|---|
| [`sibyl`](https://pub.dev/packages/sibyl) | Laws, verdicts, `oracleProperty`, calibration, the `HistorySource` engine interface and the hegel adapter |
| [`sibyl_flutter`](https://pub.dev/packages/sibyl_flutter) | `oracleWidgetProperty` for widget oracles |
| [`sibyl_gaps`](https://pub.dev/packages/sibyl_gaps) | The gap-finder CLI: mutants of owned code, built in and judged in one test run |
| [`sibyl_lints`](https://pub.dev/packages/sibyl_lints) | An analyzer plugin with the `pure_model` rule |
| [`skills/`](skills) | Agent skills: explore, explain, design, setup, review, evaluate-review |

## Quickstart

Add sibyl as a dev dependency. It brings hegel, pinned to the exact version
sibyl is tested against, and re-exports hegel's generators:

```bash
dart pub add dev:sibyl
```

An oracle file lives under `test/` and ends in `_test.dart`. This one holds a
bounded stack to its dartdoc ("a push at capacity throws `StateError` and
leaves the stack unchanged"):

```dart
// test/oracle/bounded_stack_oracle_test.dart
import 'package:sibyl/sibyl.dart';
import 'package:sibyl/hegel.dart';
import 'package:my_package/bounded_stack.dart';

/// A history: `'push <n>'` or `'pop'`, in order.
typedef Ops = List<String>;

const capacity = 3;

/// Up to 10 operations: a push of 0–9 or a pop.
final Generator<Ops> stackOps = lists(
  oneOf([
    integers(min: 0, max: 9).map((n) => 'push $n'),
    sampled(['pop']),
  ]),
  maxSize: 10,
);

/// The model: a plain list that follows the dartdoc. It stops where
/// production must throw, because the driver stops there too.
List<Observation> model(Ops ops) {
  final items = <int>[];
  final expected = <Observation>[];
  for (final op in ops) {
    if (op == 'pop') {
      if (items.isEmpty) {
        return [
          ...expected,
          const Observation('throws', 'StateError: Bad state: empty'),
        ];
      }
      expected.add(Observation('pop', items.removeLast()));
    } else {
      if (items.length == capacity) {
        return [
          ...expected,
          const Observation('throws', 'StateError: Bad state: full'),
        ];
      }
      items.add(int.parse(op.substring('push '.length)));
      expected.add(Observation('push', List.of(items)));
    }
  }
  return expected;
}

void main() {
  oracleProperty<Ops, List<Observation>>(
    id: 'stack.capacity',
    law: const Law(
      statement:
          'A push at capacity throws StateError and leaves the stack '
          'unchanged; pop returns the most recent element.',
      authority: 'BoundedStack dartdoc',
      limits: 'Values are small ints; capacity is fixed at 3.',
    ),
    owns: const ['lib/bounded_stack.dart#BoundedStack'],
    examples: const [
      ['push 1', 'push 2', 'pop'],
      ['push 1', 'push 2', 'push 3', 'push 4'],
    ],
    label: (ops) => ops.join(', '),
    generated: hegelHistories(stackOps),
    model: model,
    driver: (ops, observe) {
      final stack = BoundedStack(capacity);
      for (final op in ops) {
        if (op == 'pop') {
          observe('pop', stack.pop());
        } else {
          stack.push(int.parse(op.substring('push '.length)));
          observe('push', stack.items);
        }
      }
    },
    check: (ops, actual, expected) =>
        differs(
          'trace',
          actual: [for (final o in actual) (o.checkpoint, o.value)],
          expected: [for (final e in expected) (e.checkpoint, e.value)],
        ) ??
        pass,
    calibrations: [
      Calibration(
        name: 'pop returns the oldest element',
        history: const ['push 1', 'push 2', 'pop'],
        corrupt: (observations) => [
          ...observations.take(2),
          const Observation('pop', 1),
        ],
        checkpoint: 'trace',
        difference: 'expected 2, actual 1',
      ),
    ],
  );
}
```

`dart test test/oracle/` runs it as a group named `stack.capacity`: one
`example: <label>` test per example, `determinism`, one `calibration: <name>`
test per calibration, and one `generated` campaign of up to `runs: 100`
histories that hegel draws and shrinks. A driver throw is recorded as a
`throws` observation (`'<Type>: <message>'`), so production errors are
judged like any other value; a throw in `model:` or `check:` is an
`OracleError`, an oracle bug. Against a stack that drops its oldest element
instead of throwing, the campaign shrinks to the minimum and fails with:

```text
OracleViolation: law 'stack.capacity' violated at checkpoint 'trace'
  law: A push at capacity throws StateError and leaves the stack unchanged; pop returns the most recent element.
  difference: at [3].$1: expected 'throws', actual 'push'
  ...
  history: ['push 0', 'push 0', 'push 0', 'push 0']
  replay: dart run sibyl:replay dart test/oracle/bounded_stack_oracle_test.dart 'stack.capacity generated' 7
```

The full fixtures are `packages/sibyl/test/fixtures/stack_oracle.dart`,
`stack_generated_oracle.dart` and, for a widget oracle,
`packages/sibyl_flutter/test/fixtures/stepper_oracle.dart`.

### Replay a failure

Every campaign prints its seed and replay command before its first history.
If shrinking changes the violation, the failure also shows the original
checkpoint, difference and history. Copy the replay command from the
failure or campaign output and run it from the package root.

```bash
dart run sibyl:replay dart <suite> '<full test name>' <seed>
dart run sibyl:replay flutter <suite> '<full test name>' <seed>
```

For a seeded replay the command disables hegel's failure database and
verifies that the named campaign drew a history with that seed. Examples,
determinism checks and calibrations replay without a seed. A replay exits
successfully only when exactly one test with the supplied name ran and passed.

The line carries no `fvm` prefix; add it when the repository pins its SDK
with fvm. hegel's own hint ("add reproduce: to your hegelTest() call") does
not apply to sibyl.

### Find gaps

`sibyl_gaps` mutates the code that oracles own and reports every mutant no
law catches:

```bash
dart run sibyl_gaps --package <dir> [--only <lib file>] [--no-mutants] [--gaps-of <report dir>] [--out <dir>] [--flutter-root <dir>]
```

Run it from `packages/sibyl_gaps` of this checkout, or from a package that
has `sibyl_gaps` as a dev dependency.

- It reads `owns:` from every `oracleProperty`/`oracleWidgetProperty` call in
  `test/**/*_test.dart`, without running them. `owns:` must be a list of
  string literals at each call: `'lib/x.dart'`, `'lib/x.dart#Name'` or
  `'lib/x.dart#Class.member'`.
- It makes mutants only in owned ranges, with its own mutators (ported
  from dart_mutant 0.2.2), and builds them all into the owned files at once:
  each function body with mutants gets a copy per mutant behind a switch.
  One start of the test runner compiles that once, runs the owner tests
  twice on unchanged code (refusing a red or flaky baseline), then runs only
  the owner tests that reached the mutated function. It runs batches in
  fresh isolates and confirms a kill by running that batch on unchanged code.
  Calibrations run only on unchanged code.
  Oracles that need the root isolate (the Flutter test binding) run there,
  with the baseline run again after every kill. The files are put back
  afterwards, and by the next run if a run is killed.
- A mutant the compiler refuses is a compile error, found in the same start.
  One outside every function body (an initializer) gets a start of the test
  runner of its own.
- The two mutators that need types in dart_mutant (`MethodExpression`,
  `ReturnValue`) work from names here, without resolving the package: a few
  more `MethodExpression` mutants than dart_mutant makes (a `DateTime` member
  on a `TZDateTime`), and the compiler drops those that do not compile.
- `DateTimeBoundary`, its own, moves each `isBefore`/`isAfter` boundary by
  one instant: `a.isBefore(b)` becomes `!a.isAfter(b)`, and an inclusive
  `a.isBefore(b) || a.isAtSameMomentAs(b)` becomes `a.isBefore(b)`. A
  survivor means no law pins what happens when the two times are equal
  (an interval that ends exactly when the next one starts).
- Its own date and time mutators, each the shape of a bug that oracles of
  real code found: `CalendarDay` (`DateTime(y, m, d + 1, …)` becomes the
  same date moved by 24 hours, which differs across a daylight saving
  change), `TimePrecision` (a date constructor loses its finest components),
  `TimeComponentsSwapped` (month and day, or two neighbouring time
  components, swap), `TimeZoneRelabel` (`TZDateTime.from(x, l)`, the same
  instant, becomes `x`'s wall clock read in `l`, and back),
  `ConversionRemoved` (`.toUtc()`, `.toLocal()` dropped) and
  `CompareSwapped` (`a.compareTo(b)` becomes `b.compareTo(a)`).
- The general operators of PIT, Stryker, cargo-mutants and mutmut that
  dart_mutant lacks, made from the syntax: `BitwiseOperator` (`&` ↔ `|`,
  `<<` ↔ `>>`, `~x` → `x`, …), `LogicalOperandDropped` (`a && b` becomes
  `a` and `b`), `SwitchArmsSwapped`, `PatternGuard` (`when c` becomes
  `when true`/`when false`), `CaseBodyRemoved` (a case becomes `break;`),
  `BreakContinue`, `ReturnDefault` (a returned `bool` negated, a number,
  string or collection returned as `0`, `''` or empty), `ThrowRemoved`,
  `CascadeSectionRemoved`, `CollectionEmptied` (a set or map literal),
  `SpreadRemoved` and `AssignmentRemoved` (`x ??= y;`).
- With no filter, the baseline includes every oracle in the package. With
  `--only`, it includes the selected file's owners even if the file yields
  no mutants. A keyed rerun selects only owners of matching mutants.
- `--no-mutants` runs the selected oracles once and skips mutation coverage.
  It ignores `--gaps-of`. Its report cannot seed a rerun.
- For a long check, use `dart run sibyl_gaps start --package .`, then
  `dart run sibyl_gaps watch --log <path>` with the printed log. See the
  [background commands](packages/sibyl_gaps/README.md#background-checks).
- `--out` (default: a fresh temp dir) receives `plan.json`, `mutation.json`,
  `summary.md` and `gaps.json`. `--flutter-root` names the Flutter SDK of a
  Flutter package when neither `FLUTTER_ROOT` nor the running Dart tells it.
- `--gaps-of <report dir>` reruns survivors and timeout gaps from a completed
  report with mutant keys for this package. The report says how many matched
  the current code. Use a full run to judge changes outside that selection.

What it costs, on two date and time files of a production Flutter app (a pub
workspace, Flutter 3.50, macOS arm64), against running dart_mutant itself (a
start of the test runner per mutant):

| File | dart_mutant | sibyl_gaps, cold | sibyl_gaps, warm |
|---|---|---|---|
| File A (26 owned mutants) | 706 s | 14.3 s | 4.1 s |
| File B (193 owned mutants) | 799 s | 9.0 s | 8.3 s |

"Cold" is the first compile of the app's tests after a fresh clone. On the
mutants both make (182 of file B), every status was the same.

One greppable line per gap, each followed by a directive:

```text
sibyl_gaps: gap survived lib/x.dart:L12:C5 <mutatorName> '<original>' -> '<replacement>' owners=<id>[,<id>]
```

A mutant that spends 10 seconds running tests without a kill gives a
`gap timeout` line and a replay command in `summary.md`. See
[how mutants are judged](packages/sibyl_gaps/README.md#how-mutants-are-judged).

Then `outside-owned` (info), `indeterminate` (timeouts without a known budget),
`warning: unowned <file>` and a count line. A refusal prints
`sibyl_gaps: refused: <cause>` and one `fix:` line.

| Exit code | Meaning |
|---|---|
| 0 | Completed, no owned gaps |
| 1 | Owned survivors or timeout gaps remain |
| 2 | Refused (bad arguments, non-literal or missing `owns:`, a red or unstable baseline, a test runner that cannot start) |
| 3 | Internal error |

### Lint

The `sibyl_lints` analyzer plugin adds `pure_model`, which flags
`DateTime.now`, `DateTime.timestamp`, `Random`, `Timer`, `Stopwatch` and
`clock.now` written inline in the `model:` and `check:` arguments. Turn it on
in the top-level `plugins:` section of the root `analysis_options.yaml`:

```yaml
plugins:
  sibyl_lints:
    version: ^0.1.0
    diagnostics:
      pure_model: true
```

This repository dogfoods it with `path: packages/sibyl_lints`.

## Agent skills

`skills/` holds seven agent skills, ported from upstream's `oracles-*` skills
with the tooling swapped to Dart (pub, hegel, sibyl_gaps, analyzer plugins):

| Skill | Use it to |
|---|---|
| `sibyl-explore` | probe an area, propose laws, build the first oracle, triage failures, close gaps |
| `sibyl-explain` | compare what a caller sees before deciding which behavior to guarantee |
| `sibyl-visualize` | draw a history, set of runs or law question from records or labeled simulations |
| `sibyl-design` | write or change an oracle, and close its gaps |
| `sibyl-setup` | add the packages, the `pure_model` lint and the `AGENTS.md` block to a repository |
| `sibyl-review` | review oracle work, including model independence |
| `sibyl-evaluate-review` | act on review findings without losing any |

Install them with `npx skills add STUDITEMPS/sibyl` (or `npx skills add <path to
this checkout>`), or copy a `skills/<name>/` directory into `.claude/skills/` or
`.agents/skills/`.

## Libraries

| Import | What it gives you |
|---|---|
| `package:sibyl/sibyl.dart` | `oracleProperty`, `Law`, `Observation`, `Observe`, `Verdict`, `Pass`, `pass`, `Violation`, `differs`, `Calibration`, `HistorySource`, `OracleViolation`, `OracleError` |
| `package:sibyl/hegel.dart` | `hegelHistories(generator)`, the hegel `HistorySource`; `hegelUnsupportedReason`, `registerHegelCampaign`, and hegel's generators (`integers`, `lists`, `oneOf`, …), re-exported. The only library that imports hegeltest |
| `package:sibyl/runner.dart` | The seam for engines and `sibyl_flutter`: `Oracle`, `judge`, `registerUnits`, `campaignBody`, `campaignSeed`, `replayLine` and friends |
| `package:sibyl_flutter/sibyl_flutter.dart` | `oracleWidgetProperty`: the same options, a `WidgetTester` driver, and a hegel `Generator` as `generated` |
| `package:sibyl_gaps/sibyl_gaps.dart` | The gap finder as a library (`gapsMain`, `findGaps`, `scanOwns`, `classify`, ...); the `sibyl_gaps` executable wraps `gapsMain` |
| `package:sibyl_lints/main.dart` | The analyzer plugin entry point (`plugin`) with the `pure_model` rule |

Each package has a README with a minimal example.

## Project state

0.1.0 is the first release: the API may still change before 1.0. sibyl runs
on the Dart VM, and hegel's native library covers macOS arm64, Linux x64 and
arm64, and Windows x64 and arm64; elsewhere generated campaigns are skipped
with a reason while examples and calibrations still run. What is not ported
yet is listed under [Deferred concepts](#deferred-concepts).

## Contributing

Issues and pull requests are welcome; pull request titles follow
[Conventional Commits](https://www.conventionalcommits.org).

The workspace pins Flutter 3.50.2 (Dart 3.14.2) through fvm.

```bash
./tool/check.sh       # hermetic gate: pub get, format, analyze, all package tests, skills
./tool/lint_smoke.sh  # proves the sibyl_lints plugin loads through analysis_options.yaml
```

## Upstream pin

Ported from [TanStack/oracles](https://github.com/TanStack/oracles) at commit
`3091a9ea5027a847681e0f7e30bf7352851d3b13` (@tanstack/oracles 0.0.4).

Last reviewed on 2026-12-24 through upstream
[`e8f20f7`](https://github.com/TanStack/oracles/commit/e8f20f7a599e2d565eac2d383eaea7570847a2b2)
(@tanstack/oracles 0.0.11). Sibyl adopted
[condition priority and timeout progress](https://github.com/TanStack/oracles/pull/492),
[marker cleanup](https://github.com/TanStack/oracles/pull/499) and
[the visualization skill](https://github.com/TanStack/oracles/pull/493).
The [shared store](https://github.com/TanStack/oracles/pull/489) relies on
the evidence cache, which remains deferred.

The 2026-12-22 review covered upstream
[`30ccd1c`](https://github.com/TanStack/oracles/commit/30ccd1cbecde855ea2954d48268aea583bdc03c1)
(@tanstack/oracles 0.0.8). Sibyl adopted the
[mutant judging changes](https://github.com/TanStack/oracles/pull/484)
at function granularity. The Node evidence cache has no Dart counterpart.

The 2026-12-21 review covered upstream
[`442421d`](https://github.com/TanStack/oracles/commit/442421d09b95ef231b358308218a1085ec9b3524)
(@tanstack/oracles 0.0.7). Sibyl adopted the
[baseline selection](https://github.com/TanStack/oracles/pull/467),
[one-pass check and directory diagnostic](https://github.com/TanStack/oracles/pull/472)
and [background commands](https://github.com/TanStack/oracles/pull/473).
Sibyl's `--only` already selects a source file. Its ownership ranges are
explicit, and `unowned` still describes a whole file with no owner.

The 2026-12-14 review covered upstream
[`ef99779`](https://github.com/TanStack/oracles/commit/ef99779e3cee77c93fa87e4792f38e0084d294ac)
(@tanstack/oracles 0.0.7). Sibyl adopted
[guarded replay](https://github.com/TanStack/oracles/pull/445) and
[`--gaps-of`](https://github.com/TanStack/oracles/pull/421) from Kyle
Mathews and Isaac's changes, and
[first-failure details](https://github.com/TanStack/oracles/commit/bd3090dfa3246b556277061b8758fc46a5ec2bf4)
and [gap columns](https://github.com/TanStack/oracles/commit/4be1e98b44946dc0eb6ab176c4e4c5460282f21e)
from Manuel Schiller's branches. Sibyl's Dart API already requires both
`owns:` and a structured `Law`. An empty ownership list still supports
standalone oracle tests. The gap finder already uses a fixed seed for the
baseline and recognizes class names in `owns:`.

## Deferred concepts

- reach/states with `tc.cover`, and coverage-split survivors (`unreached` vs `not-judged`)
- call-tree ownership through a resolved AST
- a controlled clock on `package:clock`/`fake_async`
- fixed-seed campaigns and kills that count only on reproducible routes
- a `model_independence` lint
- a gaps evidence cache or daemon
