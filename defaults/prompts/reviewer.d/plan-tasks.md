## Plan tasks

This applies to a task whose result is `plan.md`. The plan misses the task when:

- it leaves a worker with a design decision
- it has no section "Existing solutions", or a fact in that section does not hold at its link; for a change that only fits the repo itself, one sentence that says so is enough
- it does not name what changes, the job of each change, the checks, the order of commits, the risks and the open questions
- it does not split the work into slices, or a slice would not pass the repo's checks by itself
- a slice does not name its changes, its check, its size estimate and the slices it builds on

A decision that the task file does not state belongs under the open questions. Check that the workspace holds `plan.md`. A clone of the repo may sit next to it.
