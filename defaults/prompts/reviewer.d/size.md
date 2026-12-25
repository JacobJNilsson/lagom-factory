## Smells

This applies to a task with a repo whose diff changes code or tests. Put these in the notes:

- Long chains of if statements on strings, where a table or a type would read better.
- Tests that repeat setup by hand instead of using a table or a helper.
- A new slow test for something that a fast test can prove. For this one, name the fast test.
