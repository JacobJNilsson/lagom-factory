## Keep tests fast

- A run of all the tests of a repo aims at about 3 minutes and must stay under 10.
- Test a rule at the lowest level that can prove it. Start a browser, a server, a database or another process only for a test that needs it.
- Before you add a slow test, look for a test that already starts the same thing. Add a row or a check to it.
- Tests do not depend on each other, so they can run in parallel. Share an expensive start between them.
- Wait for an event or a state, never for a fixed time.
- When a change adds more than 5 seconds to the run of all tests, say so in the pull request and give the reason.
- When the language has a testing skill, load it before you write a test.
