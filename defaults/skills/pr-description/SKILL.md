---
name: pr-description
description: Writes the title and body of a pull request. Use when a pull request is about to be opened or its body updated. That includes a pull request that ends a larger task. Skip when the user writes the text themselves.
---

# PR description

The reviewer decides from this text whether to merge. Give them the problem, then the solution, then how dangerous the change is.

## Title

Write the outcome in the imperative, with a capital first letter and no period. "Stop lending a book that another reader has reserved", not "Update the lending rules". Leave out commit type prefixes.

## Body

By default the body is very short, a few sentences in three parts.

1. The problem. Say what goes wrong or what is missing, so that a reader who does not know the code can weigh the change against it. A sentence that only says what the code does now is not a problem.
2. The solution. Say what the change does about the problem, at the level of the product or the system. Name a code detail only when the reviewer must weigh it to decide.
3. How dangerous the change is. Say who or what suffers if the change is wrong, and what it takes to set things right. "Only Sunday visitors use this entrance. Unlocking the old door undoes the change." When the repo's flow adds its own risk section, that section is the danger part.

When the change must merge or deploy in a set order, say so in the first line.

The body grows with the change. A change that crosses services, changes stored data, or alters a public interface needs more sentences in the part that carries the weight. Add a part of your own when the reviewer needs it to decide. Each added part helps the reviewer make a decision, or it goes.

Leave out what the diff and CI already show: the files, the commits, and the test output.

## The reader

Write for a reviewer who did not see your session and who reads the text months later. Keep a sentence only when that reader can act on it or check it in the repo or in CI. Leave out facts about your own machine and answers to questions that nobody asked. Leave out the history of your attempts, such as a value that you tried and dropped.

Write in the contributor's own voice. Name no person as the source of a decision.

## Update a body

The user edits bodies by hand. Fetch the current body before you rewrite it, and keep each difference from your last version. Those differences are deliberate edits.

Follow the `technical-writing` skill for the sentences.
