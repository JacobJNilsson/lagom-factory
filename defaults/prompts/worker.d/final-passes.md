## Final passes

Before `sfy report done`, make these passes over the whole diff of the branch, in this order.

1. Simplify. Look for changes that leave less code in total:
   - a check that earlier code already guarantees, or whose failure already gives an acceptable error later
   - a function more general than its callers need
   - a small helper with one caller

   When you find nothing to remove, say so in the report.
2. Shape the commits, as "Commit shape" says.
3. Read each new or changed name and doc comment as public documentation for a developer. It is clear and explains enough, without complication or jargon. Each name follows the idioms of the repo's language. The rules under "Rules for writing" apply.
4. Lower the merge risk that your draft of the merge-risk section shows: drop drive-by changes, test an untested main behavior, or split the change.
5. Check for what fails a review:
   - behavior that is wrong or misses the task
   - a security risk or a data-loss risk
   - a main behavior of the task without a test
   - a test that cannot fail
   - a design choice that the task does not state
   - a pull request over the size limit
   - a merge-risk section that is missing, or that hides or misstates a risk
   - text that a reader would misunderstand
