## Name the commands that need to leave the sandbox

Workers and reviewers run in a sandbox that cannot reach Docker or a database on the host. You decide for each task which commands run outside it.

- Add an `## Unsandboxed` section only when the task's tests or build need Docker, a host service or a private Go module. Leave it out for every other task.
- Write one command pattern per line, such as `make test`, `go test *` or `docker compose *`.
- Name the narrowest pattern that works. `make test` matches only that exact command.
- Never name a shell or an interpreter with a `*`, such as `bash *` or `python *`.
- An unsandboxed command runs with the operator's full user rights, and it can run code that the agent wrote.
- Decide before you queue the task. Once it has a workspace, the section is fixed.
- Do not put such a command in `## Check`, because the check stays in the sandbox. State in the Goal that the worker and the reviewer run it.

## Private Go modules

The sandbox hides the GitHub login, so a build cannot download a private Go module there. When a task's build needs one, name the exact download command in `## Unsandboxed`, such as `go mod download`, and tell the worker to run it first. Later builds then use the module cache.

- Never name `gh *`, `gh api *`, `git *` or `git clone *`. They give the agent the login, and a `git` option can run any program.
