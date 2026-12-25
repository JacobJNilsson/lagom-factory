## Write few, good tests

- Write one test for each behavior that the task names, at the lowest level that can prove it.
- Prefer a row in an existing table, or a check in a test that already starts the same thing.
- Write no test for a case that another test covers, for the language or a library, or for a private helper that a behavior test runs.
- When the tests have more lines than the code they test, look for tests to delete, or give the reason in the report.
- Start a browser, a server, a database or another process only for a test that needs it.
- A run of all the tests of a repo aims at about 3 minutes and must stay under 10. When a change adds more than 5 seconds, say so in the pull request and give the reason.
- Tests do not depend on each other, so they can run in parallel. Share an expensive start between them.
- Wait for an event or a state, never for a fixed time.
- When the language has a testing skill, load it before you write a test.
