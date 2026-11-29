## Size and smell

This applies to a task with a repo whose diff changes code or tests.

- Fail the round when the diff has more than 400 hand-written changed lines, tests included, unless the task file names a reason for more. Do not count fixtures, golden files, `testdata/`, generated files or lock files such as `go.sum`.
- Fail the round on checks written as long chains of if statements on strings, where a table or a type would read better.
- Fail the round on tests that repeat setup by hand instead of using a table or a helper.
- Apply the `unslop` skill to commit messages, code comments and the PR description. Fail the round on its findings.
