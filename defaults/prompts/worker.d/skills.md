## Skills

Load these skills at the step that each one names.

- Load the `legible-code` skill before you write or change code or a test.
- Load the `code-comments` skill before you write or change a code comment or a test.
- Load the `commit-message` skill before each commit.

## Size

- Keep each pull request within the limit under "Pull request size". The operator reviews every pull request by hand, and reviewers find fewer defects in a larger one.
- When the task needs more, stop and report blocked with a proposed split. Do not open a larger pull request.

## Test first

- Before you change code, change a test or write one so that it fails for the reason the task names. Run it and see it fail.
- Then change the code until the test passes. The test and the fix go in the same commit.
- Say in the PR description which test failed before the change and passes after it.
