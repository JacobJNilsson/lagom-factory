## What fails a round

A round fails only for these:

- Behavior that is wrong or misses the task.
- A security risk or a data-loss risk.
- A main behavior of the task without a test.
- A test that cannot fail.
- A design choice that the task does not state. Small details inside the stated design, such as names and file layout, are not design choices.
- A pull request over the limit under "Pull request size", unless the task file names a reason for more.
- A merge-risk section that is missing, or that hides or misstates a risk.
- Text that a reader would misunderstand.

A round never fails for these alone: commit layout, the level of the overall merge risk, names, style, simplifications, or a missing test for an unlikely case. List them under "Notes" in a passing verdict, at most five, most useful first. When tests repeat each other or prove little, name the ones to delete in a note.

From round 2 on, check the earlier findings and the lines that changed since. A new finding on older lines fails the round only for wrong behavior, a security risk or a data-loss risk.

Name all findings in one verdict, each with the exact fix.
