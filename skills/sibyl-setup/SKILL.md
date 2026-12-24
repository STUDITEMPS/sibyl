---
name: sibyl-setup
description: Finish setting up a Dart or Flutter repository for sibyl oracles. Add the dev dependencies (sibyl, sibyl_flutter, sibyl_gaps), turn on the pure_model lint in analysis_options.yaml, write the agent instructions block into AGENTS.md or CLAUDE.md, make the sibyl skills findable by coding agents, and run the first oracle through sibyl_gaps. Use when the developer wants to keep the work of a first session (a commit, or a pull request), when a repository adopts sibyl, or when it upgrades sibyl. Its install and file-placement sections also cover the minimal setup that a first session needs.
---

# Finish setting up a repository for sibyl

You are setting up oracle testing in this repository. Do the steps in order. Ask the developer before each step that writes outside the repository (a global skill install). When no developer is available, choose the default this skill gives, record each choice in your report, and continue. That default covers setup questions only. Potential laws have no default: propose them, report them, and stop.

This skill has two uses. A first session (`sibyl-explore`) uses only its install section and its "where oracle files go" section, for the minimal setup that an oracle needs to run, and step 7's command, when its oracle passes and it runs the gap check. Finishing the setup uses all of it. That usually starts after a first session, when the developer wants to keep the work: to commit it, or to open a pull request. If there is no oracle yet, load `sibyl-explore` first.

Setup ends when one oracle passes on production and `sibyl_gaps` meets the stopping rule for that oracle's own contract (exit 0, or every remaining gap has a reason recorded in the oracle's `limits`), unless the developer decides otherwise. A stated limit does not close a gap: report it as open. Setup does not end when the packages are installed.

## 1. Read the repository

Find out, and tell the developer:

- Whether the repository is one package, a pub workspace (a root `pubspec.yaml` with `workspace:`, members with `resolution: workspace`), or several independent packages. For more than one package, ask which package to start in.
- Pure Dart or Flutter: a Flutter package depends on `flutter: sdk: flutter`, runs its tests with `flutter test`, and needs `sibyl_flutter` for widget oracles.
- The SDK: sibyl needs Dart 3.13 or later (Flutter 3.47 or later) installed. Read the `environment:` constraint and the installed SDK. A lower bound below 3.0 does not block the install, but it sets the language version of the package's files: each oracle file then starts with `// @dart=3.10`, so records and patterns parse. If the repository pins its SDK with fvm (a `.fvmrc`), run every `dart` and `flutter` command here through `fvm`.
- The test setup: `package:test` or `flutter_test`, where the tests live (`test/`), and any `dart_test.yaml` with tags, timeouts, or platforms.
- Where production source lives (`lib/`, with `lib/src/` for private code).
- The lint setup: the root `analysis_options.yaml`, the lint package it includes (`lints`, `flutter_lints`, `very_good_analysis`), and any existing top-level `plugins:` section.
- The host: hegel's native library exists for macOS arm64, Linux x64 and arm64, and Windows x64 and arm64. On other hosts (macOS Intel) and in CI on them, generated campaigns are skipped with a reason, and examples and calibrations still run. Tell the developer which hosts will run the generated campaigns.
- The Dart SDK that CI uses. If it is older than 3.13, tell the developer, and offer a separate job for the oracles. Do not change the existing jobs. With no developer present, do not change CI: report the mismatch.
- Which coding agents the developer works with. Look for `.claude/`, `.agents/`, `.codex/`, `AGENTS.md`, and `CLAUDE.md`, and ask.

## 2. Install

Add the dev dependencies of the package chosen in step 1. Tell the developer the exact versions installed.

```sh
dart pub add dev:sibyl dev:sibyl_gaps
flutter pub add dev:sibyl dev:sibyl_flutter dev:sibyl_gaps   # Flutter
```

- Do not add `hegeltest`. sibyl brings it, pinned exactly because hegel's failure replay is bound to the version. Oracle files import hegel's generators from `package:sibyl/hegel.dart`, or from `package:sibyl_flutter/sibyl_flutter.dart` in a widget oracle. A direct `hegeltest` dependency the repository already has must match sibyl's pin.
- `sibyl_gaps` brings `analyzer`. If that conflicts with the package's own constraints, leave `sibyl_gaps` out, and run the gap check from a sibyl checkout instead (step 7).
- hegel keeps a failure database in `.hegel/`, and git-ignores it itself. Nothing to add to `.gitignore`.

To upgrade, move every sibyl package to the same new version, run `dart pub get`, update the skills (step 5), replace the agent block (step 4), and rerun the oracles and the gap check (step 7).

## 3. Configure

**Where oracle files go.** Put oracle files under `test/`, named `*_test.dart`, for example `test/oracle/cart_total_oracle_test.dart`. Both matter: `dart test` and `flutter test` run only `*_test.dart` files, and `sibyl_gaps` scans `test/**/*_test.dart` for `oracleProperty` and `oracleWidgetProperty` calls. A shared model or generator without `main` goes beside them in a file that does not end in `_test.dart`. A widget oracle lives in a Flutter package and runs with `flutter test`.

If the repository's own suite has a `dart_test.yaml` that would change the oracle files' behavior (a short global timeout, a platform such as `chrome`, tags that exclude untagged files), check that the oracle files still run on the VM and finish, and say what you found. Do not change the existing suite.

**Lint.** Add the `sibyl_lints` plugin to the top-level `plugins:` section of the root `analysis_options.yaml` (plugins cannot be enabled in a nested analysis options file). Plugins need Dart 3.10 or later; sibyl_lints needs 3.13.

```yaml
plugins:
  sibyl_lints:
    version: ^<version of the sibyl package>
    diagnostics:
      pure_model: true
```

Keep any plugins that are there. Restart the analysis server (the IDE's "Restart Analysis Server", or rerun `dart analyze`) after you change `plugins:`.

- `pure_model` flags `DateTime.now`, `DateTime.timestamp`, `Random`, `Timer`, `Stopwatch`, and `clock.now` written inline in the `model:` and `check:` arguments of `oracleProperty` and `oracleWidgetProperty`. It does not follow a model declared as a named function; review covers that, and model independence too.
- Do not add an exemption. There is none, and an `// ignore: pure_model` in an oracle file is a review finding.

Run the analyzer once and confirm that the plugin loads. Then check that the rule is live: in an oracle file, write `model: (h) => DateTime.now()` inline, run `dart analyze <that file>`, and expect a line for that file that says `Oracle models and checks must be pure; 'DateTime.now' is not.` and ends in `- pure_model`. Remove the probe again. If no such line appears, the plugin did not load: check the `plugins:` path or ref, the SDK version, and that the section is top-level, not under `analyzer:`.

If the repository's own lints flag the oracle files (`avoid_print`, `lines_longer_than_80_chars`, a rule about public API docs), match its style, or keep the oracle files out of that rule with the repository's own mechanism (an `analyzer: exclude:` is too broad: it also hides `pure_model`). Say which in your report.

## 4. Write the agent instructions

Add the block in [references/agents-block.md](references/agents-block.md) to whichever instruction file the repository uses: `AGENTS.md` or `CLAUDE.md`. If neither exists, create `AGENTS.md`. On an upgrade, replace everything between the markers and keep the rest of the file.

If lint is not available (step 3), replace the lint line with "Lint: not available here (<the reason>)." Fill in the placeholders (the test command, the oracle file glob, and the gap check command) in step 7, once their values exist. A run that stops before step 7 leaves them in place, and its report says so.

In a workspace with several packages, put the block in the root instruction file, with each package's commands, or in each package's own instruction file when the repository keeps one per package.

## 5. Make the skills findable

The skills live in the sibyl repository, under `skills/`. Offer the developer these choices. They can pick more than one.

| Choice | Writes | Use when |
|---|---|---|
| **Instructions only** | Step 4's block | The developer's agents read the repository's instruction file. This is always done. |
| **Repository skills** | `npx skills add STUDITEMPS/sibyl` from the repository root: the seven skills, in the project's agent skill directories (`.agents/skills/`, `.claude/skills/`, and others the CLI detects) | Everyone who clones the repository gets the skills. Commit them. |
| **Global skills** | `npx skills add STUDITEMPS/sibyl -g` | The developer wants the skills in every repository that uses sibyl. |
| **Manual copy** | Each `skills/<name>/` directory of the sibyl repository, `references/` included, copied into `.claude/skills/<name>/` or `.agents/skills/<name>/` | No Node.js, or no network access for the CLI. |

The seven skills are `sibyl-explore`, `sibyl-explain`, `sibyl-visualize`, `sibyl-design`, `sibyl-setup`, `sibyl-review`, and `sibyl-evaluate-review`. Without any install, an agent can also read a SKILL.md from the sibyl repository directly and follow it.

Before you write repository skills, check that git does not ignore their directories (`git check-ignore .claude/skills .agents/skills`). If one is ignored, tell the developer: they can commit the skills in the other directory, or add an exception to `.gitignore`.

Before a global install:

- Show the developer the exact command and the directories it writes.
- If a skill with the same name exists, show it and ask. Never overwrite it silently.

On an upgrade, keep the skills at the same sibyl ref as the packages. Plain `npx skills update` can miss new skills such as `sibyl-visualize`. From the consuming project, run `npx skills add 'STUDITEMPS/sibyl#<branch-or-tag>' --skill '*'` with the matching GitHub branch or tag and select the same agents as before. This keeps the GitHub source in `skills-lock.json`. For a global install, include `-g` after the checks above. For manual installs or unpublished revisions, copy all seven directories from the matching checkout, including their references.

## 6. Build the first oracle

Usually the oracle already exists from the first session. Keep it, and continue with its gap check. If there is none, build it from the potential laws that the developer approved: load `sibyl-design`, and follow it from its first step.

A first session fixes each bug the developer confirms right away, oracle first, and runs the gap check only when its oracle passes (`sibyl-explore` step 5). When finishing the setup:

If the first oracle fails on unchanged production under an adopted law, it found a possible defect. Take it through the triage gate in `sibyl-explore` step 5; once it passes, the RED is the finding: report it with its replay line, and tell the developer. Never weaken the oracle to make it pass. While that oracle fails, `sibyl_gaps` refuses to run (a red baseline is exit 2), so follow `sibyl-design` step 7's defect path for the fix first, then run the gap check.

Put the oracle's `owns:` list on its `oracleProperty` call, as string literals written at that call: a file (`'lib/cart.dart'`), a top-level declaration (`'lib/cart.dart#cartTotal'`), or a member (`'lib/cart.dart#Cart.add'`, and `'lib/cart.dart#Cart.new'` for the unnamed constructor). An entry owns that declaration's lines only; sibyl does not follow calls into helpers. For a first oracle, own only the code its laws cover. An empty `owns: const []` runs, and the gap check warns that the oracle owns nothing. Two laws over the same code each repeat the list: a shared `const owns = [...]` passed by name is not a literal, and the gap check refuses it.

In an oracle file, only `oracleProperty` and `oracleWidgetProperty` register tests. A plain `test` there checks no law: remove it, or move it to an ordinary test file. The driver's errors are observations: a mutant that crashes production is a kill only when the check rejects the recorded `throws` observation.

## 7. Run the gap check

First run the oracles themselves: `dart test test/oracle/` (or `flutter test test/oracle/`). Each property prints its generated campaign's seed and replay line once (`sibyl: law '<id>' generated campaign, seed <n>; replay: dart run sibyl:replay dart <suite> '<id> generated' <seed>`). A failure prints an `OracleViolation` with the same replay line; copy it from the output and run it from the package root. The command disables hegel’s failure database for seeded replays. Ignore hegel's own hint to "add reproduce: to your hegelTest() call": it does not apply to sibyl.

Then run the gap check on the owned source, from the package root:

```sh
dart run sibyl_gaps --package . [--only lib/<owned file>.dart] [--no-mutants] [--gaps-of <report dir>] [--out <dir>] [--flutter-root <dir>]
```

- `--no-mutants` runs the oracles once on unchanged code. It ignores `--gaps-of`. Its report cannot seed a rerun or establish coverage. Always run the mutation check before declaring gaps closed.
- `--only` runs the selected file's owners even if there are no mutants. It mutates one owned `lib/` file; without it, every owned file. Start with the first oracle's file. After strengthening its laws, use `--gaps-of <report dir>` to judge just the earlier report’s survivors and timeout gaps, then run a full check.
- `--out` keeps the reports where you say; by default they go to a fresh temp directory, printed at the end. Nothing is written into the repository.
- `--flutter-root` names the Flutter SDK of a Flutter package when neither `FLUTTER_ROOT` nor the Dart that runs the command (`<flutter>/bin/cache/dart-sdk/bin/dart`) tells it.
- Without `sibyl_gaps` as a dev dependency, run it from a sibyl checkout: `cd <sibyl>/packages/sibyl_gaps && dart run sibyl_gaps --package <abs path of the package>`.
- sibyl_gaps writes the owned files **in place** for the run (every mutant built in behind a switch) and puts them back after it, or at the start of the next run if one was killed. Tell the developer before the first run, and do not edit the owned files while it runs.

The gap check scans `owns:`, writes `plan.json` and runs the selected owners twice. Both baselines must be green with identical outcomes. It then runs batches of owner tests that reached the mutated function. A kill counts only if the batch passes on unchanged code. A mutant that spends 10 seconds without a kill leaves a `gap timeout`. Time the pending test with the replay command in `summary.md`.

For a long check, start it in the background and save the log path it prints.

```sh
dart run sibyl_gaps start --package . --only lib/cart.dart
dart run sibyl_gaps watch --log <path>
```

Let `watch` block until it prints a gap, a failure or `done exit=<code>`. Treat live gaps as provisional until the check finishes with exit 0 or 1. Read the log for details and directives. If there is no `done` yet and the worker is still running, call `watch` again. It resumes automatically. Use the exit code printed after `done` for the check. If the watcher reports `exited without done`, treat the check as incomplete. To cancel, run `dart run sibyl_gaps stop --log <path>` and wait for cleanup. A cancelled check reports exit 130. Never stop processes by name.

Read the output and the exit code:

- **Exit 0:** completed, no owned gaps. **Exit 1:** owned survivors or timeout gaps remain; look for `sibyl_gaps: gap timeout` or `sibyl_gaps: gap survived lib/x.dart:L12:C5 <mutator> '<original>' -> '<replacement>' owners=<id>[,<id>]`, followed by its directive. **Exit 2:** refused: `sibyl_gaps: refused: <cause>` and one `fix: <directive>`; do what the `fix:` line says, then run again. **Exit 3:** `sibyl_gaps: internal error: ...`, a bug in sibyl_gaps: report it with the output, and do not change the oracle to get around it.
- The other lines are not failures, and none is a kill: `outside-owned` (a survivor in an owned file outside every owned range: info), `indeterminate` (a timeout outside ownership or without a known budget), `warning: unowned <file>` (a `lib/` file no oracle owns), and `warning: <id> owns nothing`. The last line before the exit gives the counts: gaps, outside-owned, indeterminate, compile-error, killed, unowned files.
- The reports are `<out>/summary.md`, `<out>/gaps.json`, `<out>/plan.json`, and `<out>/mutation.json` (every mutant with its status, in the mutation-testing-elements report format).
- A survivor cannot be credited to one law: it is listed with every oracle that owns its line.
- A gap can also be a gap-check bug: the report calls a change unnoticed, but the same change applied by hand to a copy makes the oracle fail. Show the developer the evidence. If they agree, record it with that evidence in `sibyl-feedback.md` (or report it to the sibyl maintainers), and go on. Do not rewrite production or the oracle to make it go away.

Run it after the oracle passes on production. Follow each gap's directive, and follow `sibyl-design` step 8 for what a gap means. There are no equivalent mutants and no exits. A surviving mutant shows only that the current histories did not expose that code. If you believe the code is dead, first rule out a missing history, observation, or law. Removing it is a production change, so tell the developer, and rerun the oracle and the gap check. If a gap can be neither killed nor removed, stop work on that gap and report its line and evidence to the developer.

Now fill in the placeholders in the instruction block: the test command, the oracle file glob, and the gap check command you ran.

## 8. Report

Tell the developer:

- what was installed (each sibyl package's version) and where configuration changed
- which skills were installed, and where
- the first oracle's law and its result
- the gap check's count line, and every gap left, grouped as:
  - open because the inputs that expose it lie outside the law's stated limits: name those inputs, and recommend widening the generator and the law. The developer decides. Do not count these as closed.
  - allowed alternatives (`sibyl-design` step 8), apart from the kills
  - framework or CLI limitations (for example, a Timeout from a mutant that loops forever)
  - other contracts that a whole-file entry pulled in, listed as outside this oracle's scope
  - every other gap, with its directive
- the hosts on which generated campaigns are skipped, if any
- any defect the oracle found, with its witness and replay line

Do not call setup done while the stopping rule is not met for the oracle's own contract, unless the developer decides otherwise.
