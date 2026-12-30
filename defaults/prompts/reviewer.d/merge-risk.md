## Merge risk

This applies to a task with a repo that has a GitHub remote.

The worker's done summary holds a merge-risk section, after the review notes. It starts with the plain line `Merge risk`, with no `#`. After the push, the worker copies its lines into the pull request body, under the heading `## Merge risk`. Check each line of the section against the diff:

- **Alignment** names each change that the task does not ask for.
- **Impact** names the callers, services or users that the change touches, and each sensitive path.
- **Verification** names what proves that the change works: tests, end-to-end runs, or screenshots for a user-facing change.
- **Rollback** says whether a plain revert undoes the change. For a one-way door, it gives the steps to recover.
- **Error detection** says whether a failure would show or pass silently.
- **Overall** is low, medium or high, with one sentence that says why.
