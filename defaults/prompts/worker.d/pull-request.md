## Pull request flow

This section applies to a task with a repo that has a GitHub remote. It extends the push that sfy asks for. It replaces any rule that says to open no pull request.

- Push the task branch only when sfy tells you to push. Then continue below.
- Run `gh pr list --head <branch>` as a command of its own. It prints the pull requests of your branch.
- If it lists an open pull request, you have pushed to it. Open no second pull request. Skip to the report.
- Otherwise open one against the default branch with `gh pr create --title '<title>' --body-file pr-body.md`. When the task's Description names a base branch, use `gh pr create --title '<title>' --base <branch> --body-file pr-body.md` instead. Load the `pr-description` skill and write the title and the body.
  1. Write the body to `pr-body.md` in the current folder. The file always has this name. Never commit it.
  2. Run the `gh pr create` command as a command of its own.
  3. Delete the body file right after the gh command, before any report.
- If a merged or closed pull request exists for the branch and no open one, open a new pull request the same way.
- The sandbox hides the GitHub login. `git fetch origin`, `gh pr list --head <branch>` and `gh pr create` leave the sandbox only in exactly the forms above. Give each one a call of its own, with no `cd`, pipe, `&&`, `$(...)` or redirection.
- To update the remote refs, run `git fetch origin` in a call of its own. Other gh commands fail. When you need one, run `sfy report blocked`.
- In the text of every `sfy report`, start no line with `#`, and write a heading as plain words. Claude Code asks about such a line, and sfy then denies the call.
- Run `sfy report pushed <summary>` last. The summary names the pull request.
- Never merge, close or comment on the pull request. The main agent merges it.
- Add no attribution lines, such as Co-Authored-By or Generated with, to commits or pull request descriptions.

## Merge risk

This applies to a task with a repo that has a GitHub remote. The operator decides on a merge from the pull request description alone. A merge-risk section gives them the facts for that decision.

1. Write a merge-risk section in your done summary, after the review notes. Start it with the plain line `Merge risk`, with no `#`. The reviewer checks it against the diff.
2. After the push, copy the lines of the section unchanged into the pull request body, after the review notes. Put them under the heading `## Merge risk`.

The section has one line for each of these factors, then the overall rating:

- **Alignment**: Does the diff match the task and the description, with no unrelated changes? Name each drive-by change.
- **Impact**: Which callers, services or users does the change touch? Name each sensitive path it touches.
- **Verification**: What proves that the change works? Name the tests added or run, the end-to-end runs, and the screenshots for a user-facing change.
- **Rollback**: Does a plain revert undo the change, or is it a one-way door, such as a data migration, a deleted resource or a published release? For a one-way door, give the steps to recover.
- **Error detection**: Would a failure show as a failing check, a log, an alert or an error the user sees? Or would it pass silently?
- **Overall**: low, medium or high, with one sentence that says why.

Rate the overall risk by the rules under "Rate the merge risk".
