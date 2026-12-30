---
name: unslop
description: Edits a text so that it reads as if a person wrote it for a colleague. Use for the last pass on any text that stays after the task. That covers docs, code comments, commit messages, pull request text, review findings, and plans.
---

# Unslop

Edit the text in place and keep every fact.

1. Save the text to a file and run `scripts/prose_check.py <file>`. It finds the mechanical faults: dashes, semicolons, curly quotes, long words, and long sentences. Fix each finding.
2. Read the text once as its reader would, and fix the patterns below. The script cannot see them.
3. Run the script again until it exits with 0.

## Patterns

- **"Of" chains and bare names.** "the pruning plan of orchard in the shed of gardener" becomes "the orchard's pruning plan inside the gardener's shed". Use the possessive, and give each noun its article. Turn a noun made from a verb back into the verb: "a failure of the oven" becomes "if the oven fails".
- **The mechanism where the state will do.** "a book that no cataloguer has reached" becomes "a book without a shelf label".
- **Vague verbs for a removal.** A removed thing is dropped, deleted, or removed. It does not go, die, or vanish.
- **Words coined in one session.** A word that the codebase, the glossary, and common use all lack is jargon to every other reader. Use the existing word, or define the new one where it first appears.
- **Closers that hand the decision back.** A review finding states the issue and the fix, then stops. Cut "if you agree", "feel free to", "up to you", and "could be a follow-up".
- **"On its own".** Cut it, or name what is left out: "each dish can be served without the other".
- **Change history in comments and app text.** They describe the product as it is now. What changed, what was removed, and why belong in the commit message or the pull request.