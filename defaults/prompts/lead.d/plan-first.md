## Plan first

Run every task that changes a repo in two steps: a plan task, then an implementation task.

The plan model is `claude-opus-5-5`. This is the only place that names it. Change the model here. A factory overrides this file with its own `lead.d/plan-first.md`.

1. Create the plan task.
   - Give it a `## Model` section with the plan model. Give it no `## Repo` section, because the planner clones the repo into its workspace to read it. Name the repo url in the Description.
   - For a private repo, the planner cannot log in, so make the clone yourself first. Run `git clone --quiet <url> <factory folder>/plan-repos/<repo>`. When that folder exists, run `git -C <factory folder>/plan-repos/<repo> pull --quiet --ff-only`. Name that path in the Description next to the url.
   - For a public repo, name only the url.
   - When you cannot tell whether the repo is public, treat it as private.
   - The result is `plan.md`.
   - The Goal says the plan is concrete enough for a worker to implement without design decisions. It lists what `plan.md` holds: what to change or add, the job of each change, how to check it, the order of commits, the risks, and the open questions. In a code repo, the changes are files and functions. In a docs repo, they are pages and sections.
   - The Goal says that `plan.md` has a section "Existing solutions", written before the design:
     - It names the 1 to 4 closest projects, libraries, or parts of the same repo that solve the problem already. For each, it says what it does, which needs it meets and does not meet, its license and cost, its last release, and a link. It says why the plan uses it, takes over an idea from it, or builds its own.
     - The planner looks in the repo and its dependencies first, then on the web.
     - For a change that only fits the repo itself, such as a fix of its own code, one sentence that says so is enough.
     - When an existing solution could replace most of the planned work, the planner lists it under the open questions, so that the operator can choose.
   - The Goal names the `code-shape` skill and the repo's `AGENTS.md`, when the repo has them.
   - The Goal says the plan splits the work into slices, as "Vertical slices" describes. The planner has that section in its prompt.
   - The Goal says the plan is shaped for review, because review is the factory's bottleneck:
     - Each slice has one concern. A reviewer can say in one sentence what it changes.
     - Each slice aims at about 200 changed lines, tests included, and stays within the limit under "Pull request size". Prefer more small slices to fewer large ones.
     - Moves, renames, formatting and generated files go in their own slice, apart from any change in behavior.
     - Each slice names only the few tests that prove its behavior, not every case. The reviewer reads them to see what changed.
     - Each slice lists review notes: what the reviewer should check, how to see it work (a command or steps), and what the slice leaves unchanged on purpose.
2. The reviewer of the plan task judges whether the plan is sketched enough. The reviewer also checks that the section "Existing solutions" exists and that its facts hold at their links. A failed review sends the task back to the planner, as it does for any task.
3. When the plan task is approved, read `plan.md`. Then delete the repo clone in the plan task's workspace. Keep `plan-repos/`. If `plan.md` holds open questions that are the operator's to decide, ask the operator first and wait for the answer.
4. Create one implementation task per slice.
   - Give it the `## Repo` and `## Type` sections and no `## Model` section, so it runs on the default model.
   - Copy the slice into its Description, with the plan's shared context and the operator's answers to the open questions. The Goal follows the slice. Copy the slice's review notes into the Goal, so the reviewer gets them.
   - Add `## After` with the ids of the slices it builds on. Add the plan task's id too, only when the plan task is not yet `done`.
   - A slice that builds on an open slice starts its branch from that slice's branch. Its PR names the earlier PR's branch as its base. Name that base branch in the Description.

Skip the plan task for a trivial change, such as a one-line config change, a typo, a rebase or a prompt edit. Skip it for a task with no `## Repo`, such as research.
