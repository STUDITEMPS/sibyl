---
name: sibyl-review
description: Review oracle work done with sibyl in Dart or Flutter. Challenge whether an oracle enforces its law, whether it is the right law, whether its model is independent of production, and whether the work took a shortcut. Use for a new or changed oracle (oracleProperty or oracleWidgetProperty), a production change in owned code, or a proposed change to what an oracle promises.
---

# Review oracle work

Ask two questions: does the oracle enforce its stated law, and is that the right law to promise? A passing oracle can coexist with a wrong law. A failing one can coexist with correct production.

Read the checklist below and the `sibyl-design` skill in full before you judge anything: the design skill defines the terms, the order of the work, and the evidence each kind of change owes. Judge conformance by the requirements, not by headings or templates. After a handoff or a context reset, read them again: another agent's claim that it read them does not give you their definitions.

The repository may add its own review rules on top of this skill, in its `AGENTS.md` or its own review skill. Apply both.

## The checklist

No requirement can be met by declaring something out of reach: there are no equivalent mutants, an effect that no check observes is one the driver does not record, and a gap that nobody can kill or remove is a framework bug to report with its evidence.

1. **Authority and limits.** The `Law` names its promise (`statement`), where it comes from (`authority`: a document and section, the dartdoc, or a decision with name, GitHub login and date), and what it does not establish (`limits`). Production output is evidence, never authority.
2. **Model independence.** The model calls no production functions, methods or constructors. Types and constants are allowed. It does not reproduce production's classifier, transition, comparator, or state machine in the same shape, and it reads only the history, never production's outputs. The `pure_model` lint covers clocks and random sources written inline in `model:` and `check:`; independence, and purity of a model declared as a named function, are checked here.
3. **A literate program.** The opening comment states the law and its limits before the mechanics; prose beside the model says why its rule predicts the promised result; the histories, production path, observations, and checkpoint are explained beside their code; law, model, generator, driver, and check stay distinguishable; a change to the executable law updates its prose in the same change.
4. **Generator controls.** For a claim about generated coverage: reconstruction (every known valid example can be generated), ablation (what each dimension contributes), range (bounded domains and marginal cases), exclusion (a nearby invalid history the generator never produces). Narrowing the generator is a contract change with its own reason.
5. **Production path and observation.** The driver exercises the named public entry point and records the promised observation at the named checkpoint, in a form `differs` compares deeply (or with a meaningful `==`). The observations can show duplicates, omissions, order, or partial output when those are contractual.
6. **Calibration.** At least one `Calibration` per important law, bound to a history that passes clean, whose wrong answer reaches the intended checkpoint and is rejected with the intended `difference` (and `checkpoint`).
7. **Replay.** A generated campaign prints its seed and replay line; a failure reproduces from `dart run sibyl:replay dart <suite> '<name>' <seed>` (use `flutter` in place of `dart` after `sibyl:replay` for widget oracles). No raw `hegelTest` or `hegelFlutterWidgetTest` in an oracle file.
8. **State minimality.** A change that adds, removes, merges, or splits model state shows a legal continuation that distinguishes the states it keeps apart, or argues why merged states cannot differ.
9. **Vocabulary.** Model parts use the project's terms for shared concepts, and say so when they combine, split, or invent one.
10. **Failure fidelity and cleanup.** The driver releases what it created; widget drivers pump their own widget each run and depend on no earlier run.
11. **Second formulation.** When a reviewer names a fault production and the model could share, and a different formulation (a round trip, a recompute) could catch it, the change adds it or keeps the risk in `limits`.
12. **Review evidence.** A claim that an oracle is new, repaired, or fully audited records every applicable item here, and why the rest do not apply. A claim that a bug class is closed names the contract, history, production path, and observation boundary, the original and a nearby witness, and a wrong design rejected at the intended checkpoint.
13. **Boundary laws.** An oracle cited for a threshold or range law shows a witness that reaches the premise and a nearby in-domain witness that a plausible wrong boundary gets wrong. Cases on both sides of a threshold are not enough if a misplaced threshold still passes them all.
14. **Law-only oracle files.** No plain `test(...)` with its own `expect`, and no fixed expected answers: regressions are `examples:` judged by the same model, driver, and check.

## 1. Rebuild one observation yourself

- Follow the law's authority to its source. Read the neighboring promises there. The oracle's summary can omit an obligation that it should check.
- From the contract alone, without production, predict one promised observation for one history.
- Then trace what the oracle actually does with that history:
  - the model's rule
  - the legal histories that reach it (an example, or the generator)
  - the production path the driver calls
  - what the driver records
  - the check at the checkpoint

Every claimed model output must reach the check at its promised checkpoint. A final state can hide a wrong intermediate observation.

## 2. Check the order of the work

These are the shortcuts. Report each one as a finding. A change that contains one is not ready.

| Shortcut | What to look for |
|---|---|
| **Law after code** | An oracle written without approved potential laws, a law with no authority, or a law block that disagrees with the `Law` or the model. Also a law block that is a list of fields or law ids, not prose, or one that carries review material or open questions. |
| **Law as examples** | A law written as a list of cases, not one sentence over the domain. A proposed law with no new case that it predicts, or no law for a promise people forget. |
| **Skipped design grammar** | A trigger from `sibyl-design` step 1 fired when the laws were proposed or after a gap check, and the design grammar was not used. |
| **Production first** | A defect fix in owned code without a RED result from the extended oracle on the code before the change. A later run does not count. |
| **Unproven refactor** | A refactor of owned code without the refactor evidence in `sibyl-design` step 7. A refactor needs no RED. |
| **Re-asking an adopted law** | Stopping for approval to strengthen enforcement of a law that is already adopted, or that the task already approved. |
| **Model hacking** | A model rule changed to match production output without an authority. Production output is evidence, not authority. |
| **Dependent model** | A model that calls production functions, methods or constructors, or mirrors production's branches, so both agree on the same wrong answer. |
| **Unreached claim** | A claim about a state that no example enters. sibyl does not measure generated reach, so a state the law depends on needs an example, or a line in `limits`. |
| **Quiet exclusion** | Any `skip:`, `@Skip`, narrowed generator, added `.where`, relaxed comparison, `// ignore:`, or exemption. There is no exclusion list. |
| **Pinned only** | A fixed example where the law needs a generator dimension. |
| **Lowered budget** | Fewer `runs`, or a removed example, without a stated reason. |
| **Inserted, not refactored** | A production change that adds a branch, flag, or path beside a similar old one. Or a change that leaves code that no law needs. |
| **Unit test in an oracle file** | An ordinary test or a fixed expected answer in an oracle file. |
| **"Pre-existing" as a dismissal** | A reachable counterexample labeled as older than the change, and then left without a fix or a decision from the developer. |
| **No mutant** | A claim that a defect is closed, without a mutant, such as the original defect, that fails the oracle. |
| **An exit** | Any reasoning that calls a mutant "equivalent", an effect "unobservable", or a gap acceptable, or that counts a gap as closed because a stated limit covers it. A gap is closed only by a kill or by removing dead code. A gap recorded in `limits` meets the stopping rule, and is still open. |

The evidence counts only as a set, chosen by the kind of change (`sibyl-design` step 7): law, reach, before-and-after runs, mutant, gaps, limits. A missing item is a finding, even when the rest is strong.

## 3. Look for what the tools cannot see

The analyzer, `pure_model`, calibrations, and `sibyl_gaps` miss the weaknesses below. Look for each one across the whole oracle, not only the diff. This search is your main job.

- **Run but not checked.** A history executes the code, but the check never observes its effect. Find a line that the oracle claims, and name the mutant on it that would survive.
- **A model that copies production.** The model mirrors production's branches, classifications, or helpers, so both agree on the same wrong answer. Compare the model's structure with production, not only its results. Check every call in the model: a production function, method or constructor there is a finding, whatever it computes.
- **A generator narrower than the law.** The law claims a value domain, action, or case that the generator never produces. Examples:
  - a type or value the generator never produces (negative `int`s, `NaN`, `-0.0`, empty strings, lone surrogates, `null`)
  - an exclusion stated in prose but missing from `limits`
  - a `maxSize` or range that makes part of the claimed domain unreachable

  Check each claim in the law against a generator dimension.
- **An unweighted generator.** Histories rarely reach the capacity, limit, or empty state the law is about, and no example enters it either. Ask how often a random history gets there.
- **A late or coarse checkpoint.** The check runs only at the end of a history, or observes only a summary, so a wrong intermediate observation disappears. Ask whether a caller could see the wrong value before the checkpoint.
- **A limit that hides in-scope work.** A stated limit excludes a legal case that the law promises. Check that each limit excludes exactly what its reason covers.
- **A dismissed survivor.** A surviving mutant is called equivalent, unobservable, or out of scope, or a Timeout is counted as a kill. That is an exit, and a finding. The survivor shows a missing history, observation, or law, dead code, or a framework bug.
- **An `owns:` that misses the logic.** sibyl owns a declaration's lines only, and does not follow calls. An oracle that owns a thin public method while the logic lives in an unowned helper has its gaps hidden as `unowned`. Read the gap report's unowned and outside-owned lines.
- **An invariant guard without a witness.** A throw for a contradictory collaborator signal or an impossible state has no history that reaches it. Require a history step that simulates the contradictory signal.
- **A widget driver with carried state.** A driver that relies on a widget pumped by an earlier run, a global, or a static; or reads private state instead of finders.
- **Hidden analyzer reports.** An `// ignore:` or `// ignore_for_file:` in an oracle file, or an `analysis_options.yaml` that leaves the oracle files out, or a disabled `pure_model`.

## 4. Choose challenges for the real uncertainty

Use the instruments in `sibyl-design` when they fit. Do not run every one, and do not require a finding at every level.

- **Challenge review:** challenges enforcement, the law's statement, its suitability, or its concepts. Name the level each challenge addresses.
- **Law discovery:** for a law with no clear authority, or two readings that predict different behavior.
- **Tension scan:** for demands that collide under a concrete condition.
- **Law restructuring:** for whether merging, splitting, or replacing laws gives a better account.
- **Design grammar:** for a simplification or a growing model: what each part does, and what the change newly allows or rejects.
- **Mutant gap search:** for whether a plausible wrong implementation can pass.

Ask these questions of every model and generator:

- **What does each distinction contribute?** For each law, model field, and branch, is there a legal history that needs it? If not, it is a candidate for removal or for a simpler representation.
- **Is the complexity in the right place?** Laws stay simple, and generators may be elaborate.
- **Did the domain shrink?** A changed `where`, bound, or legality rule removes histories from the claim. That is a contract change, and it needs its own reason.
- **Does the oracle keep the contract's freedoms?** Where the contract allows several outcomes, the model must predict the allowed set. An oracle that accepts only the current implementation's choice is a finding.

When you can, use a fresh reviewer for an independent challenge. Give it the work, the sources, and the task, but not the author's preferred verdict. Label a self-review as one.

## 5. Report findings

For each finding, give:

1. The claim you challenge.
2. Its source or authority.
3. The smallest legal witness, or a concrete design consequence.
4. The evidence status: run, read from source, or a proposed experiment.
5. The repair, or the next experiment.

- **A confirmed bug:** say why the existing oracle missed it, and name the smallest general improvement: a generator dimension, an observation, or a law. A pinned example alone is not the repair.
- **Defects and proposals stay separate.** A defect breaks an accepted contract. A proposal changes the contract. A proposal must name the external standard or engineering reason behind it, and its cost. Existing behavior does not prove itself correct, and a preference does not prove a violation.
- **Setup failures and timeouts are not kills.** An `OracleError`, a compile error, a skipped campaign, a timeout gap or an `indeterminate` mutant is not evidence that a law rejected anything.

Report the supported findings and the remaining uncertainty. Do not invent findings, retire laws, or rewrite expectations to look decisive.

If the review leads to oracle edits, load `sibyl-design` before you edit. To act on the findings, load `sibyl-evaluate-review`.
