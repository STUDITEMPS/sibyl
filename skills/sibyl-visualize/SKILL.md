---
name: sibyl-visualize
description: Draw a Dart or Flutter oracle history, finding, set of runs or law question. Use when the developer types /sibyl-visualize or asks for a picture, diagram, chart, timeline, state diagram or interactive view. Also used by sibyl-explain, sibyl-explore, sibyl-design and sibyl-evaluate-review when an explanation depends on order, hidden state, work or multiple histories.
---

# Make the difference visible

In the spirit of Bret Victor's work, ask what the reader is reconstructing
from the trace. Show that relationship first. A small table often suffices.

On `/sibyl-visualize`, draw what the developer asked for or the most recent
case under discussion. Ask what to show only if neither exists. If another
skill sent you here, return to its question after drawing. Answer factual
questions directly.

## Find the records

Start where the developer's prediction and the observation differ. Gather
the original probe output, histories, gap report and law or contract. If a
record is missing, run the probe or the `dart run sibyl:replay` command
printed with the violation. Keep the seed and checkpoint with the result.

Build every mark from a record or label it as a simulation. Distinguish a
measurement from a prediction. A claim that a value reverted requires the
edit, the old value returning and the order of those events.

## Same view, different next result

Group histories by what the caller sees just before the same action.
Compare the results at the same checkpoint. Keep the caller's observation
separate from the oracle's verdict. Sometimes only the verdict differs.

For example, these **simulated** Flutter histories both show a count
of 2. The next frame after a tap depends on whether the widget accepts it.

| Before tap | Hidden state | Action | Next frame |
|---|---|---|---|
| 2 | Save complete | Tap + | 3 |
| 2 | Save pending | Tap + | 2 |

Look for one recorded fact that separates the outcomes, then try pairs.
Change that fact alone in a real probe if possible. A split might be a
proxy. A history that never reached the action says nothing about its
result. If the evidence shows no difference, leave the question open.

For longer histories, draw both paths from the shared view. Mark the
hidden fact on each path, align actions and show where the paths meet
again. Let the reader change one event and undo it while the original
stays visible. Label what runs real code, replays a recording or simulates
a result.

## Choose a view for the question

- **Why did the old value return?** Align the saved value, pending edit
  and rendered widget by event. A listener callback alone cannot tell
  you which frames a user saw. Keep the previous state in sight, as in
  [Learnable Programming](https://worrydream.com/LearnableProgramming/).
- **Could we skip a pass?** Put keys in columns and passes in rows. Mark
  the keys that reached the caller. Include the next edit to reveal work
  moved there. Distinguish measured cost, allowed cost and proven minimum.
- **Who sees the difference?** Follow one object from the caller through
  the component and back. Draw request and subscription lifetimes against
  the same events, through refresh and disposal. See
  [Seeing Spaces](https://worrydream.com/SeeingSpaces/).
- **Which repair helps?** Pair each failure with a nearby passing case.
  For two interacting edits, compare all four combinations. Group by first
  disagreement and follow it to the next user action. Let the reader go
  from a group to a history to the relevant edit without losing the group,
  as in [Up and Down the Ladder of Abstraction](https://worrydream.com/LadderOfAbstraction/).

Trace each mark to its input, observation and source. Distinguish missing
observations, mixed results, untested cases and impossible inputs. Show
how histories were selected and how many ran. Targeted samples cannot
estimate how often users encounter a problem.

## Build and check the view

Start with a few lines in chat. Build a larger view when the developer
requests one or when it helps them test a premise. Generate it from the
records with a script. Put the script and one self-contained view, such as
an HTML file with its data embedded, in a fresh directory outside tracked
files unless asked to keep them in the repository. Say how to open it.

Hide the headline and check that the difference remains visible without
interaction. Label units and colors in place. Reserve failure styling
for broken promises. Try any controls with keyboard and touch, reverse a
change and explain any case that cannot run. Verify each claim against its source.

Say what the comparison shows, what is simulated and what remains open.
Invite a correction or ask the calling workflow's question once. Follow a
surprise with a new probe, then return to that workflow. Stop once the
developer understands the consequence. A picture cannot approve a law.
