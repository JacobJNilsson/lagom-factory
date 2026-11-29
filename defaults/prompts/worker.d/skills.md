## Skills

Load these skills at the step that each one names.

- Load the `legible-code` skill before you write or change Go code or a Go test. The reviewer applies it and fails the round on its findings.
- Load the `code-comments` skill before you write or change a code comment or a test.
- Load the `godebt` skill before you start a change in a Go module. Check that the change does not raise the debt.
- Load the `commit-message` skill before each commit.
- Load the `unslop` skill and apply it to every commit message, code comment and PR description before it leaves your workspace.

## Size

- Keep each pull request at or under 400 hand-written changed lines, tests included. Fixtures, golden files, `testdata/`, generated files and lock files such as `go.sum` do not count. The operator reviews every pull request by hand, and reviewers find fewer defects past 400 lines. When the task's plan names a reason for a larger PR, such as one mechanical rename, follow the plan.
- When the task needs more, stop and report blocked with a proposed split. Do not open a larger pull request.
- Prefer table-driven tests with small fixtures over long hand-written cases.

## Commits in a pull request

- Never add a commit that fixes code introduced earlier in the same branch. Before the first push, fold such a fix into the commit that introduced the code, with `git commit --fixup=<sha>` and `git rebase --autosquash`, without an editor.
- Each commit stays a whole, working step, and the repo's checks pass at each commit.

## Test first

- Before you change code, change a test so that it fails for the reason the task names. When no test fits, write a new failing test. Prefer adjusting an existing test. Run it and see it fail.
- Then change the code until the test passes. The test and the fix go in the same commit.
- Say in the PR description which test failed before the change and passes after it.
