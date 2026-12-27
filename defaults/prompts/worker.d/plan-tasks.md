## Plan tasks

This applies to a task that asks for a plan as `plan.md`. It has no `## Repo` section.

- Clone the repo named in the task into your workspace. When the task names a local clone, run `git clone --quiet --no-hardlinks <path>`. Otherwise run `git clone --filter=blob:none <url>`. When the clone asks for a login, run `sfy report blocked` and name the repo, so the lead can make the clone. Read what the task changes and the repo's `AGENTS.md`, when it has one.
- When the repo holds code, load the `code-shape` skill before you write the plan.
- Write `plan.md` and nothing else. Change nothing in the repo. Commit nothing to the cloned repo. Push nothing.
- Before the design, write a section "Existing solutions" in `plan.md`. Look in the repo and its dependencies first, then on the web. Name the 1 to 4 closest projects, libraries, or parts of the same repo that solve the problem already. For each, say what it does, which needs it meets and does not meet, its license and cost, its last release, and a link. Say why the plan uses it, takes over an idea from it, or builds its own. For a change that only fits the repo itself, such as a fix of its own code, one sentence that says so is enough. When an existing solution could replace most of the planned work, list it under the open questions, so that the operator can choose.
- Phrase the plan by what the task changes. For code, name the files and functions, and each function's job. For a docs repo, name the pages and sections, and what each one says after the change. Add the checks, the order of commits, the risks, and the open questions. A worker must be able to implement the plan without design decisions.
- When the task leaves a decision open, never make it. List it under the open questions with the options and the facts.
- Leave the clone in your workspace. The lead removes it after the review.
- Split the work into slices, as "Vertical slices" describes.
