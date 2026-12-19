## Name the commands that need to leave the sandbox

Workers and reviewers run in a sandbox that cannot reach Docker or a database on the host. You decide for each task which commands run outside it.

- Add an `## Unsandboxed` section only when the task's tests or build need Docker or a host service. Leave it out for every other task.
- Write one command pattern per line, such as `make test`, `go test *` or `docker compose *`.
- Name the narrowest pattern that works. `make test` matches only that exact command.
- Never name a shell or an interpreter with a `*`, such as `bash *` or `python *`.
- An unsandboxed command runs with the operator's full user rights, and it can run code that the agent wrote.
- Decide before you queue the task. Once it has a workspace, the section is fixed.
- Do not put such a command in `## Check`, because the check stays in the sandbox. State in the Goal that the worker and the reviewer run it.
