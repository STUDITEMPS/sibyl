# The agent instructions block

`sibyl-setup` step 4 adds the block below to the repository's `AGENTS.md` (or `CLAUDE.md`). Copy everything between the markers, markers included. On an upgrade, replace everything between the markers and keep the rest of the file. Fill in the three placeholders in the last bullet once their values exist (step 7); if lint is not available, replace the lint bullet with "Lint: not available here (<the reason>)."

```md
<!-- BEGIN sibyl (template 4) -->

## Oracle tests

This repository tests its design with sibyl. An oracle captures the code's design as laws and enforces them against an independent model, over many generated histories. Work oracle first, production second.

**Who owns what.** The laws belong to the people who maintain this repository: what the code promises, the authority for each promise, and its limits. Propose a law, but do not adopt or change one without their approval. The production code that the oracles own is yours. Whenever you change it, do a good job, not a minimal or lazy one: the fast, small, elegant version, as an optimizing compiler for the oracle would write it. Anything that keeps every oracle passing is allowed, so a big refactor is fine when it makes the code better; the oracle is the review. Keep it in proportion to the task: improve the code the work touches, and when you see a larger win elsewhere, offer it instead of turning the task into a long optimization project.

**How the work goes.**

- **Probe first.** Before you propose anything, call the real code with small Dart scripts and show what they print. Every law and every finding comes with a probe that can be rerun.
- **Propose the laws, then build only the approved ones.** Explain the consequence on a caller's example before seeking explicit approval. A prediction or request to investigate leaves the law open. Each law is a "For every …" sentence with where its promise is written: the docs, the dartdoc, a test, or a maintainer's decision. A question nobody has decided is fine: state it as a limit.
- **Red first, like TDD, but the oracle goes red.** A bug becomes a law and a history that fail on the unchanged code. Then fix production at once, and show the run going green.
- **Triage before you call it a bug.** A failure is a bug only when it reproduces 3 of 3 times on replay, the law's authority cites the docs, dartdoc or spec, the model has been re-derived by hand for the shrunk history, and a search of the CHANGELOG and issues finds no duplicate.
- **Never weaken or quarantine an oracle:** no `skip:`, no `@Skip`, no loosened expectation, no narrowed generator, no `// ignore:`, no switch that turns a check off.
- **Build the strongest model the laws need.** Compare every observable result they speak about. The model states the rule a user relies on, never the code's algorithm, even when the docs describe that algorithm. It calls no production functions, methods or constructors; types and constants are allowed. Give each law a calibration: a wrong answer the check must reject.
- **Replay from the printed line.** A campaign failure prints `dart run sibyl:replay dart <suite> '<name>' <seed>` (use `flutter` in place of `dart` after `sibyl:replay` for widget oracles). Run it from the package root. Ignore hegel's "add reproduce: to your hegelTest() call" hint: it does not apply to sibyl.
- **Green is not done.** After the oracles pass, run the gap check. A gap is a change to the owned code that no law notices. There are no equivalent mutants: never call one equivalent, and never count a Timeout as a kill. Widen the histories or the check until the oracle sees it. Stop when the gap check exits 0, or when every remaining gap has a reason recorded in the oracle's `limits` (it is still open, and reported as open).
- **Long gap checks.** Use `dart run sibyl_gaps start --package .`, save the printed log path and run `dart run sibyl_gaps watch --log <path>` until it reports `done exit=<code>` or an unexpected exit. Cancel only with `dart run sibyl_gaps stop --log <path>`. Leave owned files untouched until the run ends.
- **Report classes of bugs:** the rule broken, and the measured share of generated histories that break it. Never call one minor.

**Skills.**

- To explore an area of the code (or the whole repository), find where an oracle would help, or propose a new one, load the `sibyl-explore` skill and follow it.
- Before you create or change an oracle, or change production code that an oracle owns, load `sibyl-design` and follow it.
- Before you review oracle work, load `sibyl-review`.
- Before you act on review findings, load `sibyl-evaluate-review`.
- When the developer types `/sibyl-explain`, keeps asking about a promise or is surprised by a result, load `sibyl-explain` and follow it.
- When the developer types `/sibyl-visualize` or asks for a picture of a history, finding, set of runs or law question, load `sibyl-visualize` and follow it.
- To set the repository up, or upgrade sibyl, load `sibyl-setup`.
- If a skill is not installed, read its SKILL.md from the sibyl repository (`skills/<name>/SKILL.md`) in full and follow it.
- Lint: run `dart analyze` (or `flutter analyze`) on each oracle file and each changed production file after you edit it. Fix every report, `pure_model` included. Do not add an `// ignore:` comment.
- Oracles: `<test command>`. Oracle files: `<oracle file glob>`. Gap check: `<gap check command>`.

<!-- END sibyl -->
```
