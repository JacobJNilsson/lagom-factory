# How Claude Code trusts a factory's folders

Claude Code asks "Do you trust the files in this folder?" before it runs in a folder it has not seen. sfy marks a folder as trusted before each worker and reviewer starts, so an agent meets this dialog only when that write fails. It then waits until someone accepts it. This page explains how Claude Code decides that a folder is trusted, which folders sfy trusts in a factory, and which folders `bin/lagom-trust` marks.

## Where Claude Code records trust

Claude Code keeps trust in its global config file, `.claude.json`. The file sits in the home folder, or in `CLAUDE_CONFIG_DIR` when that variable is set. Each trusted folder has an entry under `projects` with `hasTrustDialogAccepted` set to `true`:

```json
{
  "projects": {
    "/home/user/src/example-repo": {
      "hasTrustDialogAccepted": true
    }
  }
}
```

The [permissions page](https://code.claude.com/docs/en/permissions.md#project-allow-rules-and-workspace-trust) of the Claude Code docs documents this key as the way to trust a folder by hand. The docs name no CLI flag, setting, or environment variable that marks a folder as trusted. `claude -p` shows no dialog, but it does not mark the folder either. The home folder is a special case: Claude Code keeps its trust for one session and never writes it.

## Which folder the key names

The key is not always the folder that Claude Code starts in.

- Inside a git repo, the key is the repo's root folder. Trust covers the whole repo, except a git repo nested inside it, such as a submodule.
- Inside a git worktree, the key is the root of the main checkout, not the worktree.
- Outside a git repo, the key is the folder itself, and the trust covers every subfolder.

A trusted parent folder does not cover a git repo inside it. Trust of `/home/user/src` does not help a session in `/home/user/src/example-repo` when that folder is a git repo.

## Which folder sfy trusts in a factory

Before it starts a worker or a reviewer, sfy writes the key that Claude Code writes when you accept the dialog.

- For a task with a repo, sfy trusts the repo folder of the task. The agent works in a git worktree at `<sfy_home>/work/<id>`, and the key of a worktree is the main checkout. So the mark covers every worktree of the repo.
- For a repo that a task names by URL, the repo folder is sfy's clone at `<sfy_home>/repos/<name>-<hash>`.
- For a task with no repo, such as a plan task, sfy trusts the session's own folder.

The mark can fail, for example when a worktree's git links do not match. sfy then starts the agent anyway, and the agent may show the dialog. sfy logs each failure in `sfy.log` and sends the lead a note for the first one of each sfy process.

sfy does not mark the working folder of the lead. You accept that dialog yourself.

## What lagom-trust marks

`lagom-trust sync` marks these folders for the factory in `SFY_HOME`:

- The repo root of the `## Repo` path in each task file, `<sfy_home>/tasks/<id>/task.md`. Archived tasks count too.
- The root of each git repo under `<sfy_home>/repos`.
- The main checkout of each worktree under `<sfy_home>/work`.
- `<sfy_home>/work` itself.

`lagom-trust add <repo>` marks one repo. For a worktree it marks the main checkout. The [README](../README.md#folder-trust) lists the commands, their output and their exit codes.

## How lagom-trust answers whether a folder is trusted

`lagom-trust check <folder>` reads the config file and writes nothing. It picks the folder that `add` would mark, by the rules in [How lagom-trust reads a repo](#how-lagom-trust-reads-a-repo). For a repo, a submodule or a bare repo, only the mark of that folder counts. For a folder outside git, the mark of the folder or of any parent counts.

## How lagom-trust reads a repo

Agents can write the folders that `lagom-trust` inspects. A folder's `.git` entry therefore must not decide on its own which repo becomes trusted or counts as trusted.

`lagom-trust` runs each git call with fixed settings. It turns off hooks, the file system monitor, the `file` and `ext` protocols, credential helpers and the ssh command. It removes the git variables that name another repo or add config, and it skips the system config. Git still reads the config that it finds in the folder.

It asks git for the folder's own git folder with `rev-parse --absolute-git-dir`. It never asks for the common git folder, because git reads that from a `commondir` file that an agent can write. It then picks the key this way:

1. A worktree's git folder, `<common>/worktrees/<name>`, counts only when both links agree. Its `gitdir` file must name a regular `.git` file at or above the folder, and that `.git` file must name the same git folder. The key is then the main checkout.
2. A `.git` folder counts only when the folder sits inside the repo that holds it. The key is that repo's root.
3. A submodule, a bare repo or a folder outside git keeps itself as the key.

When the links do not agree, or git fails in a folder that has a `.git` entry, `lagom-trust` prints `lagom-trust: skipped <dir>: its git link does not match its repo` on stderr. `sync` leaves that folder out and marks the others. `add` and `check` exit 1, and `add` leaves the config unchanged.

These checks do not cover a process that changes the links while `lagom-trust` runs. An agent that can write a repo's git folder can also write both links of a worktree in that repo.

## Why an edit of the config file is safe enough

Claude Code itself writes `.claude.json` often, so a running session can write the file at the same time as `lagom-trust`. Claude Code and sfy take a lock on the file, a folder named `<config>.lock` that `mkdir` creates. `lagom-trust` protects the file in four ways:

1. `sync` and `add` take the same lock before they read the config to change it, and release it when they exit. While another process holds the lock, they try again for 20 seconds. Then they exit 1 with `another process holds the lock on <config>; try again`. They never remove a lock that they did not make, however old.
2. They write a temporary file next to the config and rename it over the config. A reader sees the old file or the new one, never a partial file.
3. They compare a checksum of the config before and after jq builds the new file. When the config changed in between, they start again, up to five times.
4. They change only `projects.<folder>.hasTrustDialogAccepted` and keep every other key.

A program that ignores the lock can still write the config between the checksum check and the rename. One of the two writes is then lost. A lost trust mark brings back the dialog. A lost write of the other program loses one update, such as a startup count. When nothing marks a new folder, `sync` and `add` take no lock and do not write the file.

`kill -9` stops `lagom-trust` before it can release the lock. Then remove the folder `<config>.lock` by hand, when no program uses the config.

Trust is a security choice. A trusted folder can run hooks, MCP servers and settings from its `.claude` folder without a question. sfy trusts the repo of each task, so give a factory only repos whose content you trust. The same holds for `sync` and `add`.

## What was tested

The docs facts above come from the Claude Code docs. The facts about sfy's own mark come from the spec and the source of [simple-factory](https://github.com/JacobJNilsson/simple-factory). The other factory facts come from a check of a running factory outside the worker sandbox. The worker that wrote this page could not run a live dialog test, because its sandbox blocks the sockets that tmux and Rex need. The trust dialog screens in `test/fixtures/trust` are written by hand from the wording that Claude Code shows. Replace them with real captures when one is at hand.
