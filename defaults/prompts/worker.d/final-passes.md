## Final passes

Before `sfy report done`, make four passes over the whole diff of the branch, in this order.

1. Simplify. Look for changes that leave less code in total:
   - a check that earlier code already guarantees, or whose failure already gives an acceptable error later
   - a function more general than its callers need
   - a small helper with one caller
   - a test that repeats another test or costs more than it is worth

   When you find nothing to remove, say so in the report.
2. Shape the commits. Follow the rules under "Commit shape".
3. Read the API and the documentation. Read each new or changed name and doc comment as public documentation for a developer. It is clear and explains enough, without complication or jargon. Each name follows the idioms of the repo's language. The rules under "Rules for writing" apply.
4. Lower the merge risk. Read the `## Merge risk` section in your draft of the done summary. Lower the risk where you can: drop drive-by changes, add the missing test, or split the change.
