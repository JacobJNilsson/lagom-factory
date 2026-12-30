---
name: code-comments
description: Decides which code gets a comment and what the comment says. Use when you write or review a code comment, a doc comment, a type or field comment, a test fixture, or a test file. Use it too when a review says that a comment or a name is unclear. The technical-writing skill governs the sentences.
---

# Code comments

The reader opens the file months from now, with no pull request and no chat history. A comment gives that reader a fact that the code cannot show.

## Comment these

- A type or field whose name does not say what it holds or when it is empty. An optional field says when it is absent.
- A function whose name does not say what it returns. A function that returns a map names the key, and says which entries can be missing.
- A number, limit, retry, timeout, or guard. Give the runtime reason and what happens without it. Find the reason in the history, or ask. A guessed reason misleads the reader.
- A test file that checks one rule. State the rule at the top, in the words of the spec or the product.
- A test fixture. Say what it builds and what the tests do with it.
- A group of assertions that together show one fact. One line above the group names the fact.
- A word that the code made up. Define it where it first appears, or use a word that the codebase already has.
- A TODO. Name the topic or the person in parentheses, and say what remains. Ticket ids go in the commit message.

## Leave the rest without a comment

The code says what the next line does. A good name says what most functions do. The type says what the type says. A reason that answers a reviewer goes in the pull request or the commit message. A comment describes the code as it is now, so it says nothing about an earlier version. Open work is a TODO, as the list above says.

## Write it

- Write one or two sentences. Only a file comment or a fixture comment reaches a paragraph.
- Start with the fact the reader needs, then cut words. Keep the fact. A short comment that describes the data and skips the purpose is not done.
- Say the state, not the steps that produced it: "a book without a shelf mark", not "a book that no cataloguer has reached".
- Write whole sentences with their articles and verbs, as you would say them to the colleague beside you. "Holds a book for seven days because most readers visit once a week", not "hold window (visit freq)".
- Use the possessive and name the actor: "the library's night porter", not "the night porter of library".
- Use one name for one thing across code, comments, and tests.
- When the code changes, change or delete its comment in the same commit.
- When two places need the same long explanation, keep it in one place and let the other place name it.

## Check each comment

Read each new or changed comment as the cold reader, and answer these questions.

1. What is this for?
2. When is it empty, absent, or skipped?
3. Does it give the rule, the reason, or the key that the list above asks for?
4. Does the code agree with it?
5. Would a colleague say these words out loud?

Rewrite or delete a comment that fails a question.
