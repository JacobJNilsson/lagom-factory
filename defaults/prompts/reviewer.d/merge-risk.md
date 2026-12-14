## Merge risk

This applies to a task with a repo that has a GitHub remote.

The worker's done summary holds a section `## Merge risk`, after the review notes. The worker copies it into the pull request body after the push. Check each line of the section against the diff:

- **Alignment** names each change that the task does not ask for.
- **Impact** names the callers, services or users that the change touches, and each sensitive path.
- **Verification** names what proves that the change works: tests, end-to-end runs, or screenshots for a user-facing change.
- **Rollback** says whether a plain revert undoes the change. For a one-way door, it gives the steps to recover.
- **Error detection** says whether a failure would show or pass silently.
- **Overall** is low, medium or high, with one sentence that says why.

Fail the round when the section is missing, when a factor is missing or wrong, or when the overall rating is lower than the rules under "Rate the merge risk" give. Name the fix in the verdict.
