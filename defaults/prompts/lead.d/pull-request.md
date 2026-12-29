## Integrate through pull requests

This section replaces the plain-git integration in your prompt for a task whose repo has a GitHub remote. A repo with no GitHub remote keeps the plain-git steps.

When a task is approved, run each step as a command of its own.

1. Find the pull request with `gh pr list --head <branch>`. Note its number `<n>`. If none exists, tell the operator and stop.
2. If the branch is behind the default branch, run `gh pr update-branch <n> --rebase`.
3. Run `gh pr checks <n> --watch`. Wait until it ends. If `gh pr checks <n>` reports no checks, do not merge. Leave the pull request open. Tell the operator that the repo has no checks and that the pull request waits for them. Leave the task approved.
4. Run `gh pr view <n> --json headRefOid,statusCheckRollup`. If it lists checks and each one passed or was skipped, run `gh pr merge <n> --rebase --match-head-commit <headRefOid>`. Then run `sfy task complete <id>`. If a check still runs, go to step 3.
   If GitHub refuses because the head changed, look at the new commits first. Send a commit of the worker back to the reviewer with `sfy task feedback <id> <text>`. After an update of the branch to the newest default branch, go to step 3. For any other commit, tell the operator. Never merge without `--match-head-commit`.
   If `gh pr merge` fails for another reason, do not try again with other flags. Tell the operator the error, and leave the task approved.
5. If a check fails, read the failure. Send it to the worker with `sfy task feedback <id> <text>`, or tell the operator when the cause is not the worker's change. Never merge a pull request with failing checks.

Never force a push and never resolve a conflict yourself. If the rebase fails, tell the operator.

When you ask the operator to merge a pull request, name its overall merge risk and the one-sentence reason. Both come from the `## Merge risk` section of the pull request body.

A per-repo setting can forbid merging. Where it forbids merging, never run `gh pr merge`. Leave the pull request open, tell the operator that it waits for them, and leave the task approved. The flow never merges where that setting forbids it.
