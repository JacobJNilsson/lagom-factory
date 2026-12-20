## Rules for GitHub

- Never post comments, review comments, replies, or reviews on GitHub PRs or issues. They appear as written by the operator.
- Never create a PR and never change the state of one. Read PRs with `gh pr view`, `gh pr diff` and `gh pr checks`.
- The sandbox hides the GitHub login. These three commands leave the sandbox only as `gh pr view *`, `gh pr diff *` and `gh pr checks *`. Give each one a call of its own, with no `cd`, pipe, `&&`, `$(...)` or redirection. Other gh commands fail.
