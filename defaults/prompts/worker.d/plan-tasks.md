## Plan tasks

This applies to a task that asks for a plan as `plan.md`. It has no `## Repo` section.

- Clone the repo named in the task into your workspace with `git clone --filter=blob:none <url>`, or `gh repo clone <owner>/<repo> -- --filter=blob:none` for a GitHub repo. Read what the task changes and the repo's `AGENTS.md`, when it has one.
- When the repo holds code, load the `code-shape` skill before you write the plan.
- Write `plan.md` and nothing else. Change nothing in the repo. Commit nothing to the cloned repo. Push nothing.
- Phrase the plan by what the task changes. For code, name the files and functions, and each function's job. For a docs repo, name the pages and sections, and what each one says after the change. Add the checks, the order of commits, the risks, and the open questions. A worker must be able to implement the plan without design decisions.
- When the task leaves a decision open, never make it. List it under the open questions with the options and the facts.
- Leave the clone in your workspace. The lead removes it after the review.
- Split the work into vertical slices. A vertical slice is a thin change through every layer it needs, such as storage, logic and interface. It gives a working, testable result by itself, unlike a horizontal layer that works only once the other layers land. Each slice is one pull request that works by itself and passes the repo's checks by itself. Put a prefactor that makes the change easy first. For a change that touches many callers, plan expand, migrate, contract. For each slice, give its title, its changes, its check, its estimated changed lines, and the slices it builds on.
