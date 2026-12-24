---
name: sibyl-explain
description: Explain a proposed sibyl law using a Dart or Flutter example before asking for a decision. Use when the developer types /sibyl-explain, is surprised by a result, keeps asking about a promise, or finds it unclear during exploration, design or review. Compare what the caller sees, test the developer's explanation and ask at most one decision question about the exact promise.
---

# Explain a law

Start with the developer's question. Answer a factual question directly.
For a question about what the code should guarantee, let the developer's
reply guide what you investigate next. Only the lead agent talks to the
developer. Helpers return the smallest pair of cases and the remaining
uncertainty to the lead.

## 1. Find the case

On `/sibyl-explain`, withdraw any pending question. Keep the exact wording
of the proposal in your notes. Earlier approvals stand unless the developer
withdraws them. Independent probes and gap checks can continue.

Explain the case they named, or the one you just asked about. If neither
exists, ask what they want explained. If a choice was pending, say what
a user would see under each answer, what each costs and why the choice
belongs to the developer. End with one question about what they expected.

> Suppose a saved name briefly changes back to the old one until the list
> reloads. Keeping the new name visible throughout would require tracking
> the edit until the reload finishes. What did you expect to see just
> after saving?

When another skill sends you here, pick up at the part that surprised the
developer. Use the example they already gave.

## 2. Check the explanation

- Ask about one missing detail at a time, and only if the answer changes
  the next explanation or experiment. Check the code and run probes for
  anything you can find out yourself.
- Follow a correction, a new source or a request to compare cases. Say
  what it changes. Keep your own hypotheses separate from what the
  developer told you. Test a challenged assumption before relying on it.
- Show an ordinary use beside the smallest case that distinguishes the
  readings. Use the same objects and checkpoint. Change one thing and
  show what the caller sees and can do next. Label each result as measured,
  predicted or illustrative.
- Start with a few lines in chat. When the developer asks for a picture
  or the comparison depends on order, hidden state, work or multiple
  histories, load `sibyl-visualize` and draw it before asking.
  Ask what they make of the example or invite a correction. If their reply
  suggests another explanation, probe it and show the result.

## 3. Identify what still needs a decision

Restate their understanding in their words so they can correct it.
Check the contract and adopted laws. Cite anything that settles the case
and return to the original task if no choice remains. If they want to
change an existing promise, show the old and new outcomes first.

Production alone gives an `observed` rule. Keep it as a limit with the
open design questions. If two readings look identical, probe for an
observation you missed. A sample cannot prove equivalence. Merging or
dropping laws, widening an allowed set or promising a tie-break needs
approval. Choose implementation details within the approved freedoms
yourself.

## 4. Ask once, then return

Explain a new promise first. Ask for approval in a later message, after
the developer has replied and shown they understand the consequence.
If an earlier reply already did that, name the exchange and ask now.
Skip the question if they already explicitly approved the promise.

Show the two outcomes at the same moment, their costs, your recommendation
and its strongest caveat. Quote the exact promise you would record. If
the wording changed, identify the change and why it matters. Ask one
decision question and allow another answer or a deferral. A coherent set
of promises can be one decision. Leave the question out of progress
updates and continue independent work.

Only an explicit decision approves those words. A prediction, analogy,
request to investigate or agreement with an explanation leaves the law
open. With no developer present, record the unresolved case and leave
the law unchanged.

Return the exact approved words and their authority to the calling
workflow, along with the example, evidence, corrections and next unknown.
For a developer decision include their name, GitHub login and date.
Show the login from `gh api user --jq .login` for correction or ask if
unavailable. Get approval for any rewording. If they do not maintain the
repository, its maintainers confirm the law on review.

Leave oracle edits to `sibyl-design`. When creating or changing the
oracle, it updates the law block, `Law.authority` and the code that
enforces the promise together.

Resume a withdrawn question only if
still needed. An explanation can lead to another experiment or a test
repair without changing a law. A gap stays open until the mutant is
killed or the code is removed.
