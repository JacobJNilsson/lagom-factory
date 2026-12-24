## Size and smell

This applies to a task with a repo whose diff changes code or tests.

- Fail the round when the diff is over the limit under "Pull request size", unless the task file names a reason for more.
- Fail the round on checks written as long chains of if statements on strings, where a table or a type would read better.
- Fail the round on tests that repeat setup by hand instead of using a table or a helper.
- Fail the round on a new slow test for something that a fast test can prove, and name the fast test.
- Apply the `unslop` skill to commit messages, code comments and the PR description. Fail the round on its findings.
