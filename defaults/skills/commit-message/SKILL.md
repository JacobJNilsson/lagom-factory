---
name: commit-message
description: Writes Conventional Commit messages that tell why the change exists. Use when a commit is about to be made. That includes a commit that ends a larger task, and each commit of split work. Skip when the user writes the message.
---

# Commit Message

Each commit should tell a story.

## Rules

- Run `scripts/check_commit.py <file>` on the message file until it exits
  with 0. It checks the subject format, sentence length, dashes, and
  attribution lines.
- Subject in imperative mood. Body: why + what (not how), with domain context.
- Mark a breaking change with `!` after the type, and explain it in the body.
- Tests: only mention when the "why" is about tests.
- Language: follow the `technical-writing` and `unslop` skills.
- Voice: write the body as you would explain the change to a colleague.
  Whole sentences, possessives instead of "of" chains, verbs instead of
  nouns made from verbs. "Removal of the repeat of the closing bell"
  becomes "Stop repeating the closing bell, so visitors leave once."

## Audience

Write for a person who did not see the conversation that produced the change.
That person works on a different machine and reads the log in six months.

Keep a sentence only if that reader can act on it, or verify it from the
repository or from CI. Remove these:

- Facts about one machine or one checkout. Examples are a tool version you
  measured locally, a stale dependency folder, and a crash on your system only.
  Keep such a fact only when it is a property of the repository. Then say where
  it comes from.
- Answers to questions the reader never asked. A sentence that exists because
  of a chat message is not automatically useful.
- The history of your work: attempts, corrections, and dead ends.
- Statements that become false after a routine upgrade.

A commit message stays in the history permanently. You cannot correct it later
without a rewrite of the history. Apply this rule before you commit.
