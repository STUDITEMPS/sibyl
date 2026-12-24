---
name: sibyl-design
description: Design, write, or change a sibyl oracle in Dart or Flutter. Start from approved potential laws, write the oracle file with its law block and code (oracleProperty or oracleWidgetProperty), choose a model, build hegel generators and examples that reach the states the law needs, write the driver, check and calibrations, show the evidence the change needs, and close gaps with sibyl_gaps until it exits 0 or every remaining gap is recorded in limits. Use for a new oracle, an oracle repair, a production change in owned code, or any change to a model, generator, driver, or check.
---

# Design an oracle

An oracle states a law, generates the histories where the law matters, and checks production against an independent model. Make the law clear enough that someone could predict an observation without reading production. The code comes after that.

Read this skill in full. Its terms (law, authority, limits, history, model, driver, observation, checkpoint, check, calibration, owns, mutant, gap) are used one way each; do not rotate synonyms. The reference shape of a pure-Dart oracle is in the sibyl repository at `packages/sibyl/test/fixtures/stack_oracle.dart` and `stack_generated_oracle.dart`; a widget oracle is `packages/sibyl_flutter/test/fixtures/stepper_oracle.dart`.

**Work in this order.** Reviewers check the order as well as the result. A shortcut moves the work into review, where each finding costs a fix, a new witness, and another round. The common shortcuts are changing production first, editing the model to match production, narrowing histories until a failure goes away, and pinning one example. `sibyl-review` step 2 lists them all.

## 1. Start from approved potential laws, then write the oracle file

**A new oracle starts from potential laws that the developer approved**, usually in an explore session (`sibyl-explore`): the laws that the authority decides. Open design questions may still be open: they are limits until the developer settles them. If no laws are approved yet, probe the behavior and propose them first, as `sibyl-explore` does, and stop for approval. Exploration and review stay in the conversation, never in the oracle file. The file is written with its law block and its code together.

Before seeking a decision, check the contract and probe a case where the readings give the caller different results. Test any assumption the developer questions. Show an ordinary use beside the case the law or design decides. Explain the consequence for the caller. If the developer asks for a picture or the explanation depends on order, hidden state, work or multiple histories, load `sibyl-visualize` and draw the comparison first. Ask what the developer makes of it.

Ask for approval in a later message once their reply shows they understand the consequence. If an earlier reply already shows they understand the consequence, name that exchange and ask now. If the result surprises them, they keep asking about the promise or their reply shows the explanation missed the point, load `sibyl-explain` and follow it.

**Decide whether the developer must approve.**

- **Strengthening an adopted law** (a missing history, example, observation, driver path, or check) reuses the law as it is. Do not propose new laws, and do not stop. Name the law in the evidence. Widening the histories inside the law's stated domain is strengthening. Changing the stated domain, a checkpoint, or `limits` is a law change.
- **Changing a law** (its promise, domain, checkpoint, assumptions, or the freedoms it allows) needs a law delta. Show the developer the old and the new law, on the same caller's example, with the probe that shows why. Follow the approval process above and rewrite the law block on approval.
- **A new law, or missing or contradictory authority,** needs the developer's approval of that potential law. An analogy to another documented rule is not authority.
- **Only an explicit decision on the proposed law counts as review.** Predictions and requests to investigate leave it open. On approval, update the law block in the same step. If the developer does not maintain the repository, its maintainers confirm the law on review.
- **The task already approved these laws?** Do not ask again. An approved potential law is an adopted law.

**Production output is evidence, never authority.** A rule that exists only because production does it is model hacking. When the law and the code disagree, the adopted law decides, not the code.

When the promise is unclear, or two readings predict different behavior, use the law discovery instrument (see "Instruments").

**Use the design grammar when any of these is true.** Do not judge whether the law is hard. Check the list when you propose the laws, again when the developer adds or splits a law, and again after each gap check:

- there are more than five laws for one boundary. Count adopted, observed and open rules even when recorded as limits. Exclude questions without a rule.
- a law has no new case that it predicts
- the model has more than one branch per law
- the work changes or simplifies an existing model
- the gap check leaves three or more gaps in one function

Say in the evidence which trigger fired, or that none did. When a trigger fires before the oracle is written, show the developer the design the grammar produced, and get their approval with the laws.

**Write the law block.** The law block is the file's opening comment, above the imports. The oracle file is a literate program, so write it as prose. That reader is a maintainer, or a developer who uses the library seriously and knows the codebase. Name internal parts without introducing them, and do not explain Dart, the library's basic ideas, or what a reader of the code can see at once. Spend the words on what such a reader could get wrong. Do not write about "a careless reader": state the case. Do not paste the template's fields or a list of law IDs. Write it as continuous prose in this order. Do not label the parts with the names below ("The hook", "The mechanism"): they are for you, not the reader.

1. **What this oracle owns**, in one or two plain sentences, about 40 words in all: the concrete promise it maintains, the public entry point and checkpoints where the promise is owed, and the owned code. A reader who stops here knows what the file is for. Name the promise itself. "The formatter matches the options the README documents" names no promise. For example: "This oracle owns `slugify`'s promise for titles, checked on the string that `slugify(title)` returns. It owns `lib/src/slugify.dart#slugify`."
2. **The contract at a glance:** a short code block, right after those sentences, that shows the public API promises this oracle maintains. A reader takes it in at one look. Give it no title, and no sentence that introduces it. Write each line as `call // → result`: the call is the public API, written the way a caller writes it, with concrete values where they make the promise clear; the result is what the caller gets back or sees; a condition goes at the end of the line, as "when ..."; an open law ends with `(open)`; when several laws share one call, write the call once, and put one `// → result` line under it for each law. Keep it to about five results. Never write an `expect`, a test helper, or a checkpoint expression there. The block never shows how production computes the answer. For example:

   ```dart
   slugify('Hello, World!') // → 'hello-world': lowercase words joined by '-'
   typeScale(ratio: 2, base: 16) // → h1 size 32 (ratio × base)
   typeScale(ratio: 2, base: 15.5) // → h1 size 31 (open)
   ```

3. **The hook:** the one concrete case that shows where the promise is easy to get wrong. Write it as code where you can. Choose its form by the oracle's shape:

   | Shape | Hook |
   |---|---|
   | State, timing, or order with a surprising rule | A question that names the surprise: "Why does a ready transaction wait?" |
   | A pure function with documented examples | The documented example, then the nearby case that a careless reading gets wrong: ratio 2 and base 16 give 32, so what does base 15.5 give? |
   | The obvious implementation is wrong | The plausible implementation and the one input where it fails: why a deep copy is not a JSON round trip |

   When two forms fit, choose the one whose case a reader is most likely to get wrong.

4. **The mechanism:** the two or three moving parts that make the behavior necessary, in plain sentences. Give each a short name (the window, the head, the applied receipt), and use the same name in the law ids, the examples' labels, and the calibrations.
5. **The laws:** each one sentence over its domain ("For every ..."), with the source of its promise in the documentation's own words where you can. Then the edges where it is easy to get wrong, and what a caller sees when the law breaks.
6. **How the oracle knows:** what the model reads to predict each law, which histories reach the edges, what the driver observes and does not observe and why, and where the check compares.
7. **Limits and open questions**, last, each with its reason.

Avoid the two generic openings: a summary that says the code does what its documentation promises, and a law that restates the implementation. A model of that law would be the same code, so it could not catch a defect.

Keep the law block to about 40 lines of prose, plus the contract code block. It never mentions a review or an open question: a point the developer has not decided appears only as a limit, with its reason. Nor does it tell the story of the session: no "the maintainer approved", "the developer deferred", or "as the probe showed". A developer's decision is stated as the rule it made, and a limit's reason is about the code ("`slugify` drops every character outside ASCII"), not about who has not decided yet. When a developer's decision is the authority for a law, write it as "Decision by <name> (GitHub <login>), <date>: <the rule>", the same way in the `Law`'s `authority`. On a team, a reader needs to know whom to ask. Take the login from `gh api user --jq .login`, or ask the developer. Write the login without an `@`, so that a copy into a pull request does not notify anyone.

**Then write the code under it.** Each boundary condition from the probes and the law worksheet becomes an example history. If there was no first session, fill in the worksheet from `sibyl-explore` step 4 for each law first. Each `oracleProperty` (or `oracleWidgetProperty`) carries one law: give each law its own property with its own `id`, so a failure names the law it breaks. The properties can share one model, generator, and driver. Each law's sentence, authority, and limits go in that property's `law: Law(statement:, authority:, limits:)`. Put prose beside the model, the generator, the driver, and the check that says why each one predicts or tests the promised result.

**Check the law block:**

- From the prose alone, a reader can predict one observation of each law. For a no-throw law, the observation is that the call returns.
- It starts with one or two sentences on what the oracle owns, then the contract code block: public API calls and their results, with no assertion or helper. Each line states the same law as its sentence.
- No law restates the code.
- Each law sentence matches the law the developer approved. If they disagree, the adopted law decides: fix the prose, and tell the developer. A new heading for a law is not a law change. A changed sentence, domain, or checkpoint is.

Keep the law block, the `Law`, and the model in step: a change to one updates the others in the same change. When a decision changes a law during the work, rewrite the law block at once, not at the end.

## 2. Freeze what the oracle must preserve

Write these down. They stay fixed while you build the oracle.

- The laws and their checkpoints, as the developer approved them.
- The owned production code: the files or declarations the oracle answers for.
- The freedoms the contract leaves open, such as the order of independent events, scheduling, or representation. The oracle must accept every allowed choice.

Do not weaken a check, history, or law in the same step that clears a failure. Make each weakening its own decision, with its own reason.

**Name the parts, then reconstruct.** Before you trust a model:

- List its actions, its state, and its observations. Give each one its job: the law sentence it serves, or the legality it decides.
- Write each model rule as one sentence of the law. Mark any rule that you added rather than found in the authority.
- Rebuild the known examples (docs, issues, existing tests) with the histories and the model. A known example that the model cannot reproduce shows a missing part or a wrong rule.
- When two rules conflict, record the conflict as an open question for the developer. Do not pick a winner.
- Name model parts the way the project names them. A model part that combines production concepts names the abstraction and lists what it combines; one that splits a concept qualifies each part; one that exists only in the model says so and takes no production name. Aligned names do not mean copied logic.

## 3. Choose the model

Build the strongest model the approved laws need: one that predicts every observation the laws make a claim about. The choice of model is yours, so do not ask the developer to pick between a complete model and partial checks.

Pick by the shape of the law, in this order, and use the first style that can state it:

1. **The observation is a function of the inputs or the whole history.** Write a pure function from the history to the expected observations. This is the default (`model: (total) => total < 5000 ? 499 : 0`).
2. **A data structure with a simple abstract view.** Write a naive reference structure, such as a `List`, a `Map`, or a sorted copy, and compare production's observable state with it at each checkpoint (the bounded-stack fixture's model is a plain list with the documented capacity rule).
3. **A lifecycle or protocol with named phases.** Write a transition table: a `const` list of `(from:, event:, guard:, to:, effect:)` records, or a `switch` over `(state, event)` pairs.
4. **A stateful API without natural phases.** Write a pure step function, `(State, Action) → (State, Observation)`, defined for every legal action, and fold it over the history.
5. **The exact output is hard to compute.** State relations between runs, such as a round trip, incremental equals recompute, or order independence. Each relation needs a calibration that shows it can fail.
6. **The contract allows several outcomes.** Predict the **allowed set**, and cite the contract clause for each choice. The check accepts any member. Never pick one outcome that the contract leaves open.

Mixing styles is fine. When two styles fit the law, draft both briefly, keep the one that states the law most directly, and name the other in the law block, so a reader can choose it later.

**Structure rules:**

- One dispatch per role. The model and the driver may each branch on the action kind once.
- The model is pure. It takes the history and returns the expected value `E`. It never reads production or driver values, never mutates its input, keeps no hidden state, and reads no clock or random source. The `pure_model` lint flags `DateTime.now`, `DateTime.timestamp`, `Random`, `Timer`, `Stopwatch` and `clock.now` written inline in `model:` and `check:`. It does not follow a named function, does not flag a `Random` created outside and captured, and does not flag `Clock` readers other than `now` (such as `clock.agoBy`); those are checked by review only.
- **The model calls no production functions, methods or constructors.** Types and constants from production are allowed (an enum, a `const` limit). Anything that computes is reimplemented the simple way, or it is not an independent model.
- The model must accept a truncated trace. When the driver throws, sibyl records a final `Observation('throws', '<Type>: <message>')` and still runs the check; a model that predicts a throw ends its expected list there (`Observation('throws', 'StateError: Bad state: full')`).
- Every model rule cites its authority.

**Banned patterns** (each is a finding):

| Pattern | Enforced by |
|---|---|
| B1: expected values captured from production (golden files, recorded snapshots, `toString()` output saved as the answer) | review |
| B2: a raw hegel campaign (`hegelTest`, `HegelRunner`, `hegelFlutterWidgetTest`) in an oracle file | review |
| B3: legality decided by a filter after generation (`.where(...)` that rejects most draws) instead of a generator that builds only legal histories | review |
| B4: a model that calls production code (functions, methods, constructors) | review |
| B5: a model or check that reads a clock or a random source | lint `pure_model` (inline code), review (named functions) |
| B6: a check whose only assertions are "does not throw", "not null", or "completes" | review (warning) |
| B7: the same expression on both sides of a comparison | review |
| B8: a model that branches on an example's label or a literal id from the generator | review (warning) |
| Unit tests (`test(...)` with an `expect`) or fixed expected answers in an oracle file | review |

B6 is about a check that stands in for a richer law. When the adopted law is itself "returns without throwing on valid input", its check may assert only that, and it needs its own calibration.

## 4. Account for every distinction

Show what each law, model field, and model branch contributes.

- **A law:** give a legal history that the other laws allow and this law rejects.
- **A model state or field:** give a legal continuation (one or more actions) after which two states that differ only in it must give different observations, or allow different actions. A FIFO queue holding `[1, 2]` and one holding `[1, 3]` agree after one dequeue and differ after two.
- **A branch or exception:** give the history that needs it. If none exists, remove it.

If you cannot find a witness, look for a simpler representation before adding more machinery. For example, three disjoint sets of ids that move between each other may be one map from id to status. Count complexity that you move into helpers, adapters, or mappings. Moving it does not remove it. The design grammar shows how to compare a simplification with the model it replaces.

**Laws stay simple. Generators may be elaborate.** Reaching a hard state can need a sophisticated generator. Put that work in the histories, not in the model.

## 5. Build histories that reach the law

A history is the `H` value an oracle judges: one input, or a list of actions. Examples (`examples:`) are hand-written histories that run as plain tests every time; the generated campaign (`generated:`) draws `runs` histories from a hegel `Generator<H>` and shrinks a failing one.

- **Generator.** For `oracleProperty`, pass `generated: hegelHistories(generator)` from `package:sibyl/hegel.dart`; for `oracleWidgetProperty`, pass the `Generator<H>` itself. Build generators from hegel's combinators, re-exported by `package:sibyl/hegel.dart` and `package:sibyl_flutter/sibyl_flutter.dart` (`integers`, `lists`, `oneOf`, `oneOfWeighted`, `sampled`, `sampledWeighted`, `.map`, `.flatMap`, `Generator.composite`). The generator produces only legal histories: legality belongs there, never in a filter after generation. Where a later action depends on earlier state (pop only when non-empty), build the sequence with `flatMap` or `Generator.composite`.
- **Shrinking.** hegel shrinks the choices behind a history, not the history itself. `flatMap`, `composite` and `where` open shrink spans; `map` does not. Keep the history plain data, so the shrunk history prints readably in the violation.
- **Changing a generator's bounds, a `where`, or a legality rule is a contract change.** Narrowing the generator removes histories from the claim. Say which previously legal histories it removes and why.
- **Examples.** Each boundary condition, each state that a law needs, and each regression becomes an example. An example must be a history the generator could produce, within its bounds. Give `label:` so test names read well (`label: (ops) => ops.join(', ')`). The first three examples also run the `determinism` test, so put fast, representative ones first. sibyl does not yet measure which states generated histories reach (reach declarations are deferred): a state that a law needs is covered only by an example that enters it, and the oracle's `limits` say so when a law depends on reach the examples do not show.
- **Need a state at least N times?** Give it N examples.
- **Weight toward the boundaries.** Random histories explore around the critical states; they do not reliably reach them. An unbiased mix of taps found sibyl's planted stepper clamp bug in about 1 of 5 seeds; three in four taps on `+` found it in 20 of 20. Use `oneOfWeighted`, `sampledWeighted`, or skewed ranges so histories climb to capacities, limits, and empties, and still keep an example at each boundary.
- **Choose the domain the law states.** A mutant can only show what the histories vary. If the generator covers part of the domain the law states (for example, totals in steps of 100 only), say so in `limits`. Better, widen it. Dart types decide the domain: `int` includes negatives and zero, `double` includes `NaN`, `-0.0` and the infinities, a `String` can hold any UTF-16 sequence, lone surrogates included, and a nullable type includes `null`. When the law is about any value of the type, those are boundary conditions the law must decide.
- **Controls, for a claim about generated coverage:** reconstruction (every known valid example can be generated), ablation (what each generator dimension contributes), range (the bounded domains and marginal cases), and exclusion (a nearby invalid history that the generator never produces).

**Choose the run budget.**

- **Cover every critical state with an example.** Never raise `runs` to reach a state.
- **Start `runs` at 100** (the default) for a fast synchronous driver; 100 runs of a pure-Dart stack oracle take about 0.2 s. Start at 25 to 50 for a driver that awaits I/O or pumps widgets.
- **Keep it fast.** A mutant gets 10 seconds across batches of reaching owner tests. Examples go first, then generated campaigns, then determinism checks. Calibrations run only on unchanged code. Aim for each oracle file to finish in a few seconds.
- **Lowering `runs`, or removing an example, is a weakening.** Give its reason in the change.
- **Seeds.** Each run picks a random seed and prints it; `SIBYL_SEED=<n>` replays it. Fixed-seed campaigns are deferred: a failure that only a random seed finds is a gap until its shrunk history is kept as an example.

## 6. Write the driver and the check

- **The driver** calls the real production entry point and records public observations with `observe(checkpoint, value)`. Its type is `FutureOr<void> Function(H history, Observe observe)`, or `Future<void> Function(WidgetTester tester, H history, Observe observe)` for a widget oracle.
  - It records production errors as observations: sibyl turns a driver throw into a final `throws` observation, so the check can reject it. A mutant that crashes production is a kill only when the check rejects the recorded error.
  - It observes the contract's return values, and the state the contract exposes, at the checkpoint where the contract owes it.
  - It records data the check can compare: `null`, `bool`, numbers, `String`, `List`, `Map`, `Set`, and records with up to eight positional fields compare deeply in `differs`; anything else compares with `==`. Convert a class instance to a record, a map, or its documented fields first.
  - It starts from fresh state every run: a new object, a new widget tree. It awaits the work it starts, and it releases what it created (`dispose`, `close`, `cancel`).
  - It waits on events, never on the wall clock. Control time with a fake clock or `fake_async` in the driver (the model and check stay clock-free), so that load on the machine cannot change a result.
  - It bounds its own run time and work, and throws a descriptive error when a bound is passed.
  - When something else needs the model (a second oracle, a probe), keep the model in a plain Dart file without `main` under `test/`, and import it.
- **Widget drivers.** Pump the widget under test at the start of every run (sibyl pumps an empty tree before each run, so nothing carries over), drive it through the tester (`tap`, `enterText`, `pump`), and read values through finders (`tester.widget<Text>(find.byKey(...)).data`), not through private state. Never depend on state from an earlier run or test.
- **The check** compares observations with the model at each checkpoint. It is the only place that reports a violation. For exact values, use `differs(checkpoint, actual: ..., expected: ...) ?? pass`; comparing whole lists of `(checkpoint, value)` records checks order, duplicates, omissions and extra observations at once. For an allowed set, accept any member. It returns `Violation(checkpoint, difference)` for anything else it rejects.
- **Calibration.** Give at least one `Calibration`: a named wrong answer, and the law that must reject it. Each one is bound to one `history:`, which must pass clean. Give exactly one of `corrupt:` (rewrites the real observations into a wrong answer) or `driver:` (a deliberately broken driver), and say what must fire: `difference:` (a `String` or `RegExp` the violation's difference must match) and, when it matters, `checkpoint:`. The calibration fails distinctly when the clean history fails, when the check passes the wrong answer, or when the check rejects it for the wrong reason. For widget oracles prefer `corrupt:`: a calibration's `driver:` gets no `WidgetTester`.
- **Ownership.** Put the owned code on the property's `owns:` list, as string literals: `'lib/x.dart'` (the whole file), `'lib/x.dart#Name'` (a top-level function, class, mixin, enum, extension, extension type, typedef or variable), or `'lib/x.dart#Class.member'` (a method, getter and setter, field, operator, or constructor; the unnamed constructor is `Class.new`). `sibyl_gaps` reads these literals without running the test, so they must be literal at each call; a non-literal list, a missing file, or a missing declaration is refused. Two laws over the same code each repeat the list: a shared `const owns = [...]` passed by name is refused.
  - An entry owns that declaration's lines only. sibyl does not follow calls: a helper that an owned function calls is not owned unless you list it, or own the whole file.
  - List only the code whose guarantees the laws state. Narrowing `owns:` to remove a gap changes the law and needs the developer’s approval. Code in an owned file outside every owned range shows as `outside-owned` (info), and `lib/` files that no oracle owns show as `unowned` (a warning): neither fails the run. Report uncovered behavior in changed files and ask whether to design its guarantees now.
  - When an entry pulls in another contract (a second API in the same file), write that contract's own oracle, or report its gaps as outside this oracle's scope.
  - Several oracles may own the same code. A surviving mutant is attributed to every owner: the report cannot say which law would have killed it.

Keep the law, its authority, and its limits in `law:`, and prose beside each part that says why it predicts the promised result.

Put `owns:`, the law, the model, the histories, the driver, and the check on `oracleProperty` or `oracleWidgetProperty`. An oracle file registers its tests only through those calls. A plain `test` in an oracle file is not an oracle: it has no law, and its kills are not law kills.

**Analyze as you go.** Run `dart analyze` (or `flutter analyze`) on each oracle file and each changed production file after you edit it, and again before you finish. Fix every report, including `pure_model`. Do not add an `// ignore:` comment. In a first session, the `sibyl_lints` plugin may not be installed yet: run the repository's own analyzer and go on.

## 7. Show the evidence that fits the change

| Work | Evidence |
|---|---|
| **Fix a defect** | The extended oracle fails on unchanged production (RED). The repaired production passes (GREEN). Neighboring laws still pass. The original defect, as a mutant, fails the oracle. |
| **Refactor without changing behavior** | The oracle files are unchanged, or only strengthened, and pass on old and new production with the same `SIBYL_SEED`. Every mutant that was killed on the old code and still exists on the new code is still killed (compare the two runs' `gaps.json` and `mutation.json`). Every new mutant in a changed function is killed, or its gap is acted on. No RED is expected. |
| **Add or strengthen an oracle over correct production** | Production passes. A calibration (a wrong answer or a corrupted trace) and a mutant fail the intended law. No RED is expected. |

A refactor that needs a changed law, check, or history is not a pure refactor: treat the law change first (step 1).

**To fix a defect:**

1. Run the extended oracle file on **unchanged** production. It must fail on the defect with an `OracleViolation` of the intended law. This is RED. A setup failure or an `OracleError` is not RED: fix the oracle first. Keep the replay line.
2. Change production, and rerun the oracle after each attempt. It also shows when an attempt breaks a neighboring law.
3. Run the oracle again, and the replay line with its seed. It passes. This is GREEN.
4. Show that a mutant, such as the original defect reapplied by hand to production, fails the oracle; then restore production.

For a defect fix, do not change production before step 1. A later run does not make up for a skipped RED.

**Clean up production once GREEN.** The oracle now protects the law, so use it to simplify:

- Refactor the code around the change. Do not insert a new branch beside an old one that does almost the same thing.
- Remove states, flags, branches, and recovery paths that no law needs. A surviving mutant shows only that the current histories did not expose the code. Before you remove it, use the mutant gap search to rule out a missing history, observation, or law, and give the contract's reason that no legal history can observe it. A green rerun of the same oracle is not that reason.
- Prefer a change that shrinks the code, or leaves its size the same. If the repository sets a size rule, follow it.
- For a larger cleanup, draft two or three designs that pass the same oracle (a table instead of branches, one state field instead of three, a recompute instead of a cache). Give each one's trade-off, and let the developer choose when the choice is theirs. Do not keep only the first design you find.
- Rerun the oracle and the gap check after each cleanup.

## 8. Close every gap

Run the gap check on the owned code (`dart run sibyl_gaps --package . [--only lib/<file>.dart]`; `sibyl-setup` step 7 has the details), then work from its report. Exit 0: no owned gaps. Exit 1: owned survivors or timeout gaps remain. Exit 2 is a refusal: do what its `fix:` line says. Exit 3 is an internal error, a bug in sibyl_gaps: report it with its stderr, and do not change the oracle. Each gap prints one line and one directive:

```text
sibyl_gaps: gap survived lib/shipping.dart:L5:C13 <mutatorName> '<original>' -> '<replacement>' owners=shipping.free-threshold
  Add a history that reaches line 5 and an observation the change alters, then make law `shipping.free-threshold` reject it — or delete the code if it is dead.
```

Do what the directive says, within the rules below.

- **Stopping rule.** Stop when `sibyl_gaps` exits 0, or when every remaining gap has a reason recorded in the oracle's `limits`. Recording a reason does not close the gap: it stays in the report, and in your evidence as open, with its line, its mutant, and its reason. The rule only says when the work on this oracle may stop.
- **There are no equivalent mutants.** A surviving mutant shows a missing history, observation, or law, or it shows dead code.
- **An effect that no check sees** is one that the driver does not record, or one that no history makes different. A changed condition can still lead to the same result when both branches agree on every generated input. Then add a history where they diverge. Otherwise, record the effect.
- **Code whose removal no legal history can observe is dead.** The gap check alone cannot show this, because its histories are a sample. First rule out a missing history, observation, or law. Then remove the code in the same change, give the contract's reason in the evidence (it is a production change), and rerun the oracle and the gap check.
- **A law that kills nothing** owns no mutated code, or its witness never varies in the histories. Check its examples and its generator. If the law still kills nothing, it may restate another law: compare the two. If every change that breaks it also breaks the other law, it restates that law: merge them, as a law change. sibyl_gaps credits a kill to no law in particular, so before you restate or delete a law, run hand mutants aimed at that law alone.
- **A survivor that the adopted law allows is an allowed alternative.** If a mutant only moves production to another member of an allowed set, report it with its line, the clause, and the history, apart from the kills. Do not strengthen the law or change production to kill it. The developer decides whether that blocks the work.
- **A stated limit does not close a gap.** If a survivor differs from the original only on inputs that the law's limits leave out, the gap is open. Report it with that reason, and recommend widening the generator and the law to say what the code promises there. If that behavior is truly not part of the contract, the code that the mutant changes is a production question for the owner. Either way, the developer decides.
- **A gap that existed before your change still counts** when it is in a function you changed. Report it with its law question.
- **Never propose an exit.** If a gap can be neither killed nor removed, it is a framework bug. Stop work on that gap, report its line and evidence to the developer, and keep working on the other gaps.
- **Validity follows the types.** A mutant is judged over the domain that the Dart types admit, so `int` includes negatives and `double` includes `NaN` and `-0.0`. A narrower domain stated only in the law's prose, such as "positive totals", does not make a mutant invalid. Cover the type's whole domain, or narrow the type.
- **Never write "equivalent" or "needs a maintainer's decision" in your report.** For a survivor you cannot kill, give the histories you tried and what they showed, and follow its directive.
- **A timeout leaves a gap.** Use the replay command in `summary.md` to time the pending test. Add an earlier example, improve the generator or add a check that rejects the change. Report a looping mutant as an open timeout gap.
- **`compile-error` mutants are counted only.** They judged nothing.
- **Few mutants are weak evidence.** sibyl_gaps has a fixed set of mutators. If it generates few mutants for an owned function, or none on a law's decisions (such as a return expression), write hand mutants for the laws it misses: change one decision in production, run the oracle, and restore it.
- **Three or more gaps in one function** fire the design grammar trigger (step 1). Stop, run the design grammar, and write its parts list for that function before you add a history. Adding histories first is the shortcut "Skipped design grammar".

Use the mutant gap search for a survivor whose missing history is not obvious.

## 9. Report the evidence

The evidence counts only as a set. One item alone proves little. Give the items that fit the kind of change (step 7).

- **Law:** the law and its authority, and whether it was reused, changed, or new.
- **Reach:** the examples that enter each state the laws need, and what the generator weights toward.
- **Before and after:** for a defect fix, RED on unchanged production (with its replay line) and GREEN after the change. For a refactor, the same oracle passing on old and new production with the same seed. For a new oracle over correct code, production passing.
- **Mutant:** a mutant, such as the original defect, and the law that rejected it, plus the calibrations that fail as intended.
- **Gaps:** the gap check's totals (its count line), each remaining gap with its reason, and any gap reported as a framework bug.
- **Limits:** the states, paths, and observations that the evidence does not cover.

Put the evidence block in the pull request description. When a change claims that an oracle is new, repaired, or fully audited, also keep the evidence in a versioned record tied to the reviewed commit.

When review findings arrive, load `sibyl-evaluate-review`.

## Instruments

Use one when its uncertainty is real. There is no required sequence. Each returns its result in the conversation; none writes the oracle file.

| Uncertainty | Instrument |
|---|---|
| The promise is unclear, or two readings predict different behavior | Law discovery |
| Production and the model may share a mistake | Challenge review |
| Two obligations collide under some condition | Tension scan |
| Laws overlap, or their concepts seem wrong | Law restructuring |
| The model keeps growing, a simplification is proposed, or the law has many interacting rules | Design grammar |
| The oracle is green but may accept a wrong implementation | Mutant gap search |

**Law discovery.** State the obligation in domain terms: for which legal histories, under which preconditions, what must be observable at which checkpoint. Trace its authority, keeping accepted contract, observed behavior, mathematical consequence, and proposed design apart. Form a plausible rival, and derive both predictions for the smallest legal case that separates them, without production. Compare an ordinary case with a nearby boundary case. Check that production has the information it needs at the checkpoint: two legal histories that look the same to it there but owe different observations show a missing input, not a bug. Return the candidate law, its source, the rival's prediction, the distinguishing witness, and the next experiment or open decision. Do not freeze an implementation accident into a law.

**Challenge review.** Start from a plausible way the account is wrong, at the level that matters: enforcement (a wrong output the oracle cannot tell apart), formulation (a missing precondition, an excessive guarantee, a wrong checkpoint), suitability (the promise itself is unsafe or unconventional, with the standard that says so), composition (obligations that conflict), or concepts (the chosen identities and boundaries). For each, build a small legal history, state the competing observations, and run the experiment when you can. Report supported defects, design objections, and untested hypotheses apart. Prefer a fresh reviewer; label a self-review as one.

**Tension scan.** Establish why each demand matters on its own; state the collision concretely ("we need A and B, but under C, A undermines B through M") with a legal history; look for a missing distinction in scope, ordering, ownership, or checkpoint; check that both obligations survive. Deleting an obligation is a trade-off, not a resolution.

**Law restructuring.** Decompose the laws into obligations, conditions, and observations; propose an organization (merge, split by authority or checkpoint, replace a concept, retire with a reason); map every original obligation to where it is kept, narrowed, strengthened, or dropped; and compare old and new predictions on a witness for each distinction the change could erase. Keeping the laws as they are is a valid result.

**Design grammar.** (1) State what the work preserves: the documented behavior, each named law, or the same observations at the same checkpoints, with the assumptions and freedoms. (2) Separate rules you found (each with its authority) from rules you added. (3) Admit a part (an action, a state field, an observation) only for a job: it rebuilds a sourced behavior, decides legality, or keeps a named law. (4) Write each rule as one sentence of the law; keep conflicts as open questions. (5) Where two parts share state or timing, ask whether the interaction carries a law. (6) Rebuild every known example; then remove each part and rule in turn, and try a different representation (three sets of ids become one map; a stored value becomes a derived one; two states with the same futures merge). Call the result a reduced model, not a minimal one. (7) Compare every simplification both ways: histories the new model allows that the old rejected (a weakening), and the reverse (a strengthening), with the scope you searched; no difference in a sample is not equivalence. (8) Offer two to four adjacent forms that keep every adopted law, with what each keeps, changes, and costs, and let the developer pick. Stop when every part has a job and a witness, and each open conflict is with the developer.

**Mutant gap search.** Design plausible mistakes before you read the tests: a lost operand, a wrong prior value, a premature clear, a duplicated event, a changed order, a skipped callback, near the changed boundaries and in wrappers, lazy getters and caches. Change one decision per mutant, run it against the unchanged baseline, and restore the code exactly. A crash outside the comparison, a timeout, a setup failure, or an unreached edit is not a kill. Classify every survivor as a missing history, a missing observation, a missing or loose law, dead code, an allowed alternative, a law question for the developer, or a framework bug. There is no "equivalent" class. Then extend the oracle, show that the extension rejects the mutant and a nearby wrong design while still accepting every allowed alternative, and rerun the gap check. Leave `git status` clean.
