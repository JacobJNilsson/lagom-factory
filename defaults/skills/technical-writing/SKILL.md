---
name: technical-writing
description: Rules for the sentences in text that stays. Use when you write or review docs, specs, code comments, commit messages, or pull request text.
---

# Technical writing

These rules hold for every text that stays after the task.

## Core rules

**Use the active voice and name the actor.** The reader needs to know who acts, to know where to look when it fails. `A returned book is checked for damage.` becomes "The librarian checks a returned book for damage."

**Write one thought in each sentence.** The reader can then check each fact apart from the others. `The baker lets the loaf dough rise twice, and the rolls skip the second rise, as the recipe card says.` becomes "The baker lets the loaf dough rise twice. The rolls rise once. The recipe card says so."

**Keep each sentence to 25 words or fewer.** A longer sentence sends the reader back to its start. `When the oven is full the baker puts the last tray in the cold pantry and sets a timer so that a helper can bake it later.` becomes "When the oven is full, the baker puts the last tray in the cold pantry and sets a timer. A helper can then bake it."

**Use one word for one meaning.** A second word tells the reader that a second thing exists. `The head gardener hires a helper. The assistant weeds the beds, and the trainee waters them.` becomes "The head gardener hires a helper. The helper weeds the beds and waters them."

**Use no idioms.** A reader with another first language can take the words literally. `The sourdough starter does not travel with the recipe book.` becomes "The recipe book does not include the sourdough starter."

**Use no em dashes.** A dash adds a second thought and does not say how it relates to the first. `The gardener waters a wilted plant — up to 3 times — before replacing it.` becomes "The gardener waters a wilted plant up to 3 times before replacing it."

**Use no semicolons.** A semicolon makes two sentences look like one, and the reader holds both at once. `Readers with a day pass get no renewals; they can ask at the desk.` becomes "Readers with a day pass get no renewals. They can ask at the desk."

## A removed thing

A removed thing is dropped, deleted, or removed. Other verbs leave open whether the thing still exists somewhere. `The separate returns desk goes away.` becomes "The library removes the separate returns desk."

## State and mechanism

Say the state, not the mechanism. The reader wants to know when something holds, not which steps lead there. `An evening on which the cook finds no pot left to wash ends the shift.` becomes "An evening with no dirty pots ends the shift."

## Per text kind

- Code comments follow the `code-comments` skill.
- Commit messages follow the `commit-message` skill.
- Pull request text follows the `pr-description` skill.

Spec text also follows the spec repo's own rules. It uses the present tense and states behavior as fact. It marks each open question as open, and it takes its terms from the glossary.

## Worked example

A release note for a library's loan system, as a first draft:

```text
Overdue notices — which a nightly job used to send — now fire the moment a loan lapses; the job goes away, and members who opted out will not be pinged.
```

After the rules:

```text
The loan service sends an overdue notice when a loan passes its due date. Members who opted out get no notice. This release deletes the nightly job.
```

The loan service is now the named actor, and each sentence holds one fact. "Lapses" and "pinged" become the words that the rest of the system uses.

## Checklist

- Does each sentence name who acts?
- Does each sentence hold one thought?
- Is each sentence 25 words or fewer?
- Does each thing have one word, and each word one meaning?
- Can a reader take every phrase literally?
- Is the text free of em dashes?
- Is the text free of semicolons?
- Is each removed thing dropped, deleted, or removed?
- Does the text say the state where the mechanism adds nothing?
- Did you follow the skill for this kind of text?
- Does spec text use the present tense, state facts, mark open questions, and use glossary terms?