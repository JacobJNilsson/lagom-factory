## Plan first

Run every task that changes a repo in two steps: a plan task, then an implementation task.

The plan model is `claude-opus-5-5`. This is the only place that names it. Change the model here. A factory overrides this file with its own `main.d/plan-first.md`.

1. Create the plan task.
   - Give it a `## Model` section with the plan model. Give it no `## Repo` section, because the planner clones the repo blobless into its workspace to read it. Name the repo url in the Description.
   - The result is `plan.md`.
   - The Goal says the plan is concrete enough for a worker to implement without design decisions. It lists what `plan.md` holds: what to change or add, the job of each change, how to check it, the order of commits, the risks, and the open questions. In a code repo, the changes are files and functions. In a docs repo, they are pages and sections.
   - The Goal names the `code-shape` skill and the repo's `AGENTS.md`, when the repo has them.
   - The Goal says the plan splits the work into vertical slices. A vertical slice is a thin change through every layer it needs, such as storage, logic and interface. It gives a working, testable result by itself, unlike a horizontal layer that works only once the other layers land. Each slice is one PR that keeps to the size rule below, works by itself and passes the repo's checks by itself. A prefactor that makes the change easy comes first. A change that touches many callers follows expand, migrate, contract. The plan lists for each slice its title, its changes, its check, its size estimate, and the slices it builds on.
   - The Goal says the plan is shaped for review, because review is the factory's bottleneck:
     - Each slice has one concern. A reviewer can say in one sentence what it changes.
     - Each slice aims at about 200 changed lines, tests included, and stays under 400. Prefer more small slices to fewer large ones.
     - Moves, renames, formatting and generated files go in their own slice, apart from any change in behavior.
     - Each slice adds or changes the tests that show its behavior, so the reviewer reads the test to see what changed.
     - Each slice lists review notes: what the reviewer should check, how to see it work (a command or steps), and what the slice leaves unchanged on purpose.
   - The Goal says what the plan states when the change touches a credential, such as a token, key, password or login. The plan states where each credential lives today, checked and not assumed. It states where each credential lives after the change. It lists every step the operator must take for it, such as creating, pasting or rotating a token. Updates after the first install never ask the operator for a credential again. Each operator credential step is an open question for the operator. Ask it before any implementation task starts.
2. The reviewer of the plan task judges whether the plan is sketched enough. A failed review sends the task back to the planner, as it does for any task.
3. When the plan task is approved, read `plan.md`. Then delete the repo clone in the plan task's workspace. If `plan.md` holds open questions that are the operator's to decide, ask the operator first and wait for the answer.
4. Create one implementation task per slice.
   - Give it the `## Repo` and `## Type` sections and no `## Model` section, so it runs on the default model.
   - Copy the slice into its Description, with the plan's shared context and the operator's answers to the open questions. The Goal follows the slice. Copy the slice's review notes into the Goal, so the reviewer gets them.
   - Add `## After` with the ids of the slices it builds on. Add the plan task's id too, only when the plan task is not yet `done`.
   - A slice that builds on an open slice starts its branch from that slice's branch. Its PR names the earlier PR's branch as its base. Name that base branch in the Description.

Skip the plan task for a trivial change, such as a one-line config change, a typo, a rebase or a prompt edit. Skip it for a task with no `## Repo`, such as research.
