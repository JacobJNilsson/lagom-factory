# lagom-factory

lagom-factory is a set of settings and prompts for sfy ([simple-factory](https://github.com/JacobJNilsson/simple-factory)), with Rex templates. "Lagom" is Swedish for "just the right amount": more than simple, not complex. A lagom factory is an sfy factory that reads the folder `defaults/` of this repo. The license is MIT, see `LICENSE`. To report a bug or run the tests, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Getting started

lagom-factory turns sfy into a working software factory. You talk to one main agent, and it hands tasks to workers and reviewers that run in terminal panes. This section takes you from a clean macOS or Linux machine to a running factory.

### Prerequisites

- [Claude Code](https://docs.claude.com/en/docs/claude-code/overview), logged in. Run `claude` once and sign in.
- [git](https://git-scm.com/downloads), the [GitHub CLI `gh`](https://cli.github.com/), and `jq`, which `lagom-trust pending`, `accept`, `add`, `sync` and `check` need. The pull request flow needs `gh`.
- [sfy](https://github.com/JacobJNilsson/simple-factory) 0.39.0 or newer, the core that lagom-factory configures.
- A terminal tool. Use [tmux](https://github.com/tmux/tmux/wiki/Installing), see [No Rex? Use tmux](#no-rex-use-tmux). lagom-factory also supports Rex, a terminal app in beta that is not public yet.
- On Linux only: `bubblewrap` and `socat` for the Claude Code sandbox. Ubuntu 24.04 and later also need an AppArmor profile. macOS needs neither.
- The skills from [agent-workflow](https://github.com/JacobJNilsson/agent-workflow), only if your GitHub login can read that private repo. You can install and check lagom-factory without them.

The install steps below cover all of these. [docs/new-machine.md](docs/new-machine.md) lists each command in full.

### Install steps

Do these steps in order.

1. Install git, `gh`, `jq`, Claude Code, and Rex or tmux. On Linux, also install `bubblewrap` and `socat`. Follow [docs/new-machine.md](docs/new-machine.md) for your system.
2. Install sfy 0.39.0 or newer. On macOS run `brew install jacobjnilsson/tap/sfy`. On Linux download the release tarball, as [docs/new-machine.md](docs/new-machine.md) describes.
3. Clone lagom-factory and run its installer. Keep the folder, because your factories and the installed commands read it. Run every later command of this list from that folder.

   ```sh
   git clone https://github.com/JacobJNilsson/lagom-factory.git ~/lagom-factory
   cd ~/lagom-factory
   ./install.sh --with
   ```

   The script links the commands into `~/.local/bin` and makes each new factory read `defaults/`. For that, it writes a `with` line at the top of `~/.sfy/config.toml`. If the file has a `with` list without the folder, the script keeps the list and tells you which folder to add. With Rex, run `./install.sh --rex --with`, which also links the Rex templates into `~/.sfy/config.d`. [Install](#install) lists what the script changes.

4. On Linux, load the AppArmor profile, as the [Linux list](docs/new-machine.md#linux) describes.
5. Set a git identity with `git config --global`, then run `gh auth login`. Pick HTTPS as the git protocol. The factory pushes over HTTPS with the `gh` login. The sandbox hides that login from agents, and it hides `~/.ssh`, so an SSH key does not work there either. Then run `gh auth setup-git`, so git uses the `gh` token. Also run `gh auth refresh -h github.com -s workflow`. Use `https://github.com/...` URLs for the repos you give the factory.
6. Run `sfy hooks install` once, from a terminal outside any agent session. It adds sfy's hooks to your Claude Code settings. `sfy register` needs them. See [Register a running agent](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md#register-a-running-agent) in the sfy docs.
7. Run the machine setup, then check the machine. Add `--multiplexer tmux` to the check if you use tmux.

   ```sh
   machine/install.sh
   machine/install.sh --check
   ```

   If your GitHub login can read agent-workflow, run `machine/install.sh --clone-skills` to get its skills. Without the skills, ignore the `skipped:` lines about them, because `--check` does not test for skills.

   On Linux with systemd, add `--slice` to `machine/install.sh` to put agents in a low-priority CPU slice. It needs systemd 254 or newer and a user bus (`loginctl enable-linger`).

   `--check` lists everything that is still missing, each with its fix. Repeat until it prints `ok: nothing is missing`. Add `~/.local/bin` to your `PATH`.

### Start your first factory

A factory belongs to a folder. Make the folder and start sfy there. With tmux, run `tmux` first and start sfy inside it.

```sh
mkdir ~/my-factory
cd ~/my-factory
sfy up
```

sfy creates the factory folder `~/.sfy/factories/my-factory/` and lists the clone's `defaults/` in the `bases` file there. It writes nothing into your folder.

The `with` key counts only for a new factory. To give a factory that exists the lagom defaults, run this in its folder, then `sfy restart` if the factory was running:

```sh
sfy up --with ~/lagom-factory/defaults
```

To make an agent session that you opened yourself the lead, run `sfy register` in it. This needs a terminal set with a `whoami` template, which Rex has, and sfy's user hooks from `sfy hooks install`. In a folder that has no factory yet, first run `sfy up --headless` from a terminal outside any agent session, because `sfy register` does not apply `with`.

To update lagom-factory, see [Updates and what can break](#updates-and-what-can-break).

### The bases file

`bases` in a factory folder lists folders, one absolute path per line. Each folder has the shape of a factory folder. sfy reads them above its built-ins and below the factory folder, and a later line wins. The `with` key and `sfy up --with` add lines to this file. sfy refuses a base folder that group or others can write, and [its docs](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md#share-a-definition-with-bases) hold the other rules.

A wrapper that runs sfy itself can source `lib/bases.sh`. It calls `add_base FOLDER DIR` for lagom's `defaults/` first and then for its own folder, so its own settings win.

### Your first task

The main agent, which sfy calls the lead, starts in your terminal as a Claude Code session. It writes task files and starts workers. Each worker on a repo works in its own git worktree, and a fresh reviewer checks each result.

- With Rex, `notes.md` and `status.md` open in panes beside the main agent. Workers and reviewers appear as windows in the Rex session `tasks`, which every factory shares, named `t<N>-<factory>` for a worker and `t<N>-<factory>-review` for a reviewer. A main agent that sfy starts, such as after `sfy restart`, is the window `<factory>` in the shared session `leads`. See [Sessions in Rex](#sessions-in-rex).
- With tmux, no panes open. Run `sfy status` for the task list. Run `tmux ls` to list the agent sessions, and `tmux attach -t <name>-worker-<id>` to watch one. `<name>` is the name of the factory folder, such as `my-factory`.
- The sfy process runs without a window. Its log is `~/.sfy/factories/<name>/sfy.log`.
- To stop the sfy process, the workers and the reviewers, run `sfy down` from a terminal outside the agent sessions. The lead keeps running. Run `sfy up` in the same folder to start again.

A change to a repo with a GitHub remote goes from your first message to a merged pull request in these steps.

1. **Folder trust.** Before each worker and reviewer starts, sfy marks a folder as trusted in Claude Code. So you normally see no trust dialog for them. For a task with a repo, that folder is the repo, or sfy's clone of a repo that the task names by URL. For a task with no repo, it is the task's own folder. Claude Code can still ask you about the folder where you start the lead.

   Trust lets the repo's `.claude` settings and hooks run. Give the factory only repos whose content you trust.

   When sfy cannot write the mark, an agent may stop at the dialog. sfy then sends the lead the note `sfy could not mark <folder> trusted`. Then attach to the session of the waiting agent and answer the dialog there. With Rex, open the window `t<N>-<name>` (or `t<N>-<name>-review`) in the session `tasks`. With tmux, run `tmux ls` to find the session, such as `<name>-worker-<id>` or `<name>-review-<id>-<round>`. Then attach to it:

   ```sh
   tmux attach -t <name>-worker-<id>
   ```

2. **Describe the change to the lead.** For a change to a repo, the lead first starts a [plan task](#plan-first) on the plan model. The plan lands as `plan.md` in that task's workspace, `~/.sfy/factories/<name>/work/<id>/`. The lead skips the plan for a trivial change, such as a typo.
3. **Answer the open questions.** The lead writes them to `notes.md` and waits for your answer. Read `notes.md` beside the lead in Rex, or in `~/.sfy/factories/<name>/notes.md`.
4. **Follow the tasks.** The lead makes one task per slice of the plan. After the review passes, the worker opens a pull request with a `## Merge risk` section and at most 400 hand-written changed lines. A plan can give a reason for a larger one. Run `sfy status` to follow the tasks.
5. **The merge.** When the review passes and the PR checks pass, the lead runs `gh pr merge <n> --rebase --match-head-commit <commit>`. The commit is the head whose checks passed, so GitHub refuses the merge when the head changed. The lead lists, checks and updates the pull request without asking. Claude Code asks you before `gh pr merge`, and your answer decides the merge. Your own Claude Code settings may allow `gh pr merge`, or you may run Claude Code in a mode that skips prompts. Then the lead merges with no question. When the repo has no PR checks, the lead does not merge and tells you. When the merge fails for another reason, the lead tells you the error.

   To keep every merge for yourself, add `no_merge = true` to `.sfy/config.toml` in the working folder of the factory. That covers every repo of the factory, unless a repo's own `.sfy/config.toml` sets `no_merge = false`. For one repo only, put the file in that repo's folder instead. For a repo that a task names by URL, that folder is the clone in `~/.sfy/factories/<name>/repos/`, which exists once the first task on it starts. With no-merge, the lead leaves the approved pull request for you. Merge it, then tell the lead, and it completes the task. Do not use the old file name `.sfy.toml`.

   sfy skips a `.sfy/` folder in the working folder that group or others can write. A common umask such as `002` creates folders like that. Then sfy ignores `no_merge`, and the lead can merge. So make the folder yours alone, and check it. Run these commands in the working folder. If `.sfy/config.toml` already has a `[table]`, add the line above the first one by hand instead of with `printf`.

   ```sh
   mkdir -p .sfy
   printf 'no_merge = true\n' >> .sfy/config.toml
   chmod go-w .sfy .sfy/config.toml
   sfy restart
   sfy config
   ```

   The restart makes the running sfy process read the new setting. `sfy config` names each override it skips, with the reason. It must list none, and it must show `no_merge = true`.

6. **Check what the repo needs.** The merge step needs CI checks on pull requests and rebase merges allowed in the repo settings. It also needs a repo that requires no human review. If your repo lacks one of these, use no-merge.

### No Rex? Use tmux

Run `./install.sh --rex` only when you use Rex.

Run `sfy up` inside a tmux pane. sfy then makes that pane the main agent. Outside tmux, sfy starts the main agent in a new tmux session, and `tmux ls` shows its name.

What the tmux path loses, because these features call Rex through `bin/sfy-rex`:

- The `notes.md` and `status.md` panes. The tmux set has no `show_lead` template. Open both files from `~/.sfy/factories/<name>/` in any viewer, or run `sfy status`.
- The shared Rex sessions, `tasks` for the workers and reviewers, `leads` for the main agents, and `sfy` for the sfy processes. With tmux, each agent gets its own session.

Everything else works the same: prompts, branch names, the pull request flow, plan first, and the writing rules.

## Updates and what can break

A `git pull` in the clone changes the prompts of every lagom factory at its next `sfy restart`. The new rules apply to each agent that starts after it. `sfy restart --update` updates sfy only.

lagom-factory needs sfy 0.39.0 or newer, the first release that reads the `with` key. An older sfy fails to load a `~/.sfy/config.toml` that holds `with`, and `machine/install.sh --check` reports that sfy with its fix. Plain `sfy` finds the factory of a folder, but when several factories there all have a name prefix, it lists them and does nothing.

`main` is the only version. lagom-factory has no tags and no releases. To hold a version, run `git checkout <sha>` in the clone, then `sfy restart`. Run `git checkout main` to follow `main` again.

An update can break a factory in four ways:

- A new sfy key that an older sfy refuses. The `agent_prefix` key of `machine/install.sh --slice` is one case. Update sfy first.
- A prompt rule that changes how agents work. The merge-risk section that every pull request now carries is one case.
- A prompt override that keeps its own copy of a shared rule. The merge-risk rating rules moved to `defaults/prompts/shared/merge-risk-rating.md`. An override of `pull-request.md` or `merge-risk.md` keeps its own copy of the rules and does not follow later changes to the shared file.
- A renamed prompt file. Your override in `.sfy/prompts/` then no longer replaces the default. The move from `prompts/main.d/` to `defaults/prompts/lead.d/` is one case.

The `## Unsandboxed` section needs sfy 0.25.0 or newer. An older sfy ignores the section, and the commands stay in the sandbox.

sfy 0.27.0 is the first release that hides the GitHub login (`~/.config/gh`) from agents. A factory with its own `deny_read` list must add `"~/.config/gh"` to it. A factory with its own `[session_rules.worker]` or `[session_rules.reviewer]` list must add the entries that lagom's `defaults/config.toml` sets for the pull request commands. A nearer list replaces the whole farther list, so a factory that skips this stays exposed or cannot open pull requests.

Run `git log --oneline ORIG_HEAD..` after the pull to see what changed.

## Layout

- `defaults/` holds the lagom defaults in the shape of an sfy factory definition. `defaults/config.toml` holds sfy's settings. `defaults/prompts/<kind>.d/*.md` holds prompt additions, which sfy appends to the prompt of each agent kind (`lead`, `worker`, `reviewer`, `worker-repo`). `defaults/prompts/shared/*.md` holds text that several kinds share, and `worker.d` and `reviewer.d` reach it through links. `defaults/skills/<name>/` holds the skills that every agent of a lagom factory gets. sfy lists `defaults/` in [the bases file](#the-bases-file) of each new factory.
- `machine/rex.toml` holds the Rex multiplexer templates. They are machine settings, so `install.sh` links the file into `~/.sfy/config.d/50-lagom-rex.toml` with `--rex`.
- `lib/layout.sh` lists each file that the installers link, with its source in the clone and its target in the home.
- `machine/root/` holds [the root helper](#root-helper) and its sudoers line. No installer links or copies them.

## Defaults

Each default below works out of the box. The table says how to override it. Override a default in the `.sfy/` folder of your working folder, such as `~/work/.sfy/`. It has the shape of a factory definition: `config.toml`, `config.d/`, `prompts/<kind>.d/` and `skills/`. The nearest `.sfy/` folder wins key by key. [simple-factory](https://github.com/JacobJNilsson/simple-factory) documents how prompt files and skills from several folders combine.

| Default | Where | Override |
| --- | --- | --- |
| `max_workers = 4` | `defaults/config.toml` | `max_workers` in `.sfy/config.toml` |
| `headless = true`: the sfy process runs detached, with its log in `sfy.log` in the factory folder | `defaults/config.toml` | `headless` in `.sfy/config.toml` |
| Code Mode for the lead: `env = { CLAUDE_CODE_EXPERIMENTAL_CODE_MODE = "1" }` in `[session_settings.lead]` | `defaults/config.toml` | `env` in `[session_settings.lead]` of `.sfy/config.toml` |
| The lead runs `gh pr list`, `gh pr view`, `gh pr checks`, `gh pr update-branch` and `lagom-status` without a prompt. `gh pr merge` still asks | `[session_rules.lead]` in `defaults/config.toml` | `[session_rules.lead]` in `.sfy/config.toml` |
| Workers run `git fetch origin`, `gh pr list --head` and `gh pr create --title * --body-file pr-body.md` outside the sandbox, and reviewers run `gh pr view`, `gh pr diff` and `gh pr checks` there. The commands need the GitHub login, which the sandbox hides | `[session_rules.worker]` and `[session_rules.reviewer]` in `defaults/config.toml` | the same tables in `.sfy/config.toml`. A list there replaces the default list |
| tmux as multiplexer, sfy's default. `./install.sh --rex` sets Rex | `machine/rex.toml`, `bin/sfy-rex` | `multiplexer` in `~/.sfy/config.toml` |
| Plan model `claude-opus-5-5` | `defaults/prompts/lead.d/plan-first.md` | `.sfy/prompts/lead.d/plan-first.md` |
| Branch names | `defaults/prompts/lead.d/branch-type.md`, `defaults/prompts/worker.d/branch-names.md` | the files of the same names in `.sfy/prompts/` |
| Notes rules | `defaults/prompts/lead.d/notes.md` | `.sfy/prompts/lead.d/notes.md` |
| Answer the operator first | `defaults/prompts/lead.d/answer-first.md` | `.sfy/prompts/lead.d/answer-first.md` |
| Worker skills, commits in a PR and test first | `defaults/prompts/worker.d/skills.md` | `.sfy/prompts/worker.d/skills.md` |
| Time budget for tests in worker rules | `defaults/prompts/worker.d/fast-tests.md` | `.sfy/prompts/worker.d/fast-tests.md` |
| PR size limit | `defaults/prompts/shared/pr-size.md` | `.sfy/prompts/lead.d/pr-size.md`, `worker.d/pr-size.md` and `reviewer.d/pr-size.md` |
| Which commands leave the sandbox | `defaults/prompts/lead.d/unsandboxed.md` | `.sfy/prompts/lead.d/unsandboxed.md` |
| Size and smell in review | `defaults/prompts/reviewer.d/size.md` | `.sfy/prompts/reviewer.d/size.md` |
| Scratch files of workers and reviewers | `defaults/prompts/shared/scratch-files.md` | `.sfy/prompts/worker.d/scratch-files.md` and `reviewer.d/scratch-files.md` |
| Writing rules | `defaults/prompts/shared/writing.md` | `.sfy/prompts/worker.d/writing.md` and `reviewer.d/writing.md` |
| Merge-risk rating rules | `defaults/prompts/shared/merge-risk-rating.md` | `.sfy/prompts/worker.d/merge-risk-rating.md` and `reviewer.d/merge-risk-rating.md` |
| glow for the `notes.md` pane | not installed. `machine/install.sh --check` prints a note when it is missing | install it yourself |
| Skills from agent-workflow (private repo) | `machine/install.sh` | `--skills-repo DIR` or `SKILLS_REPO`, or `--no-skills` |

The skills `code-comments`, `code-shape`, `commit-message`, `legible-code`, `pr-description`, `review-code`, `technical-writing` and `unslop` come with the defaults, in `defaults/skills/`. The worker rules, the reviewer rules and the writing rules use them. To override one, put a folder of the same name with its own `SKILL.md` in `.sfy/skills/`. A skill of the same name in `~/.claude/skills/` overrides nothing, so a session lists both.

### Override a default in the working folder

A factory for `~/work/web` reads the lagom defaults, then `~/.sfy`, then `~/work/.sfy/` and `~/work/web/.sfy/`. To allow six workers in every factory under `~/work`, and four in `~/work/web`:

```sh
mkdir -p ~/work/.sfy ~/work/web/.sfy
printf 'max_workers = 6\n' > ~/work/.sfy/config.toml
printf 'max_workers = 4\n' > ~/work/web/.sfy/config.toml
sfy restart
```

Run `sfy config` to see which file each setting comes from. sfy skips a `.sfy/` folder that you do not own or that others can write, and `sfy config` names it.

### Branch names

Name a branch `<type>/<slug>`.

- `<type>` is one Conventional Commits type: feat, fix, docs, chore, refactor, test, perf, ci or build.
- `<slug>` is a short summary of the change in lower case, with words joined by `-`, in about 50 characters or fewer.
- Never reuse a name that exists locally or on the remote. Add `-2`, `-3` and so on instead.
- Examples: `feat/add-export-command`, `fix/reject-empty-config-file`, `docs/new-machine-install`.

Two prompt additions apply the rule. `defaults/prompts/lead.d/branch-type.md` tells the main agent to put a `## Type` section in each task file, so sfy can name the task branch. `defaults/prompts/worker.d/branch-names.md` repeats the rule for branches a worker creates itself. Workers cannot read this README, so the worker file holds its own copy. Change all three together.

## Pull request flow

sfy pushes the task branch and integrates it with plain git by default. Two prompt additions add pull requests on GitHub with `gh` for repos with a GitHub remote.

- `defaults/prompts/worker.d/pull-request.md`: after the push that sfy asks for, the worker opens a pull request with `gh pr create --title '<title>' --body-file pr-body.md`. The pull request targets the default branch, or the base branch that the task names, with `--base <branch>` before `--body-file`. It writes the body with the `pr-description` skill, never commits the file and deletes it right after. If the pull request is open, the worker only pushes to it. Then it reports pushed.
- `defaults/prompts/lead.d/pull-request.md`: for an approved task, the main agent finds the pull request with `gh pr list --head <branch>`, runs `gh pr update-branch <n> --rebase` when the branch is behind, and waits with `gh pr checks <n> --watch`. It then reads the head commit and the checks in one answer with `gh pr view <n> --json headRefOid,statusCheckRollup`. It merges with `gh pr merge <n> --rebase --match-head-commit <commit>` only when those checks pass, then runs `sfy task complete <id>`. When GitHub refuses because the head changed, the lead looks at the new commits. A commit of the worker goes back to the reviewer. After an update of the branch, the lead waits for the checks again. For any other commit, the lead tells you. A failed check goes to the worker with `sfy task feedback`, or to the operator. When the repo has no PR checks, the lead does not merge and tells you. When the merge fails for another reason, the lead tells you the error. The flow never merges where a per-repo no-merge setting forbids it. [Your first task](#your-first-task) explains the permission prompt before the merge and how to set no-merge. A repo with no GitHub remote keeps sfy's plain-git default.

The GitHub rules sit in `defaults/prompts/worker.d/github.md` and `defaults/prompts/reviewer.d/github.md`. Both forbid comments, replies and reviews on PRs and issues. Only the worker file lets the flow change a PR. The writing rules live once in `defaults/prompts/shared/writing.md`. The worker and reviewer folders each reach that file through a `writing.md` link.

## Code standards in review

`defaults/prompts/reviewer.d/code-standards.md` applies to a task with a repo whose diff changes code or tests. It tells the reviewer to load the `review-code` and `legible-code` skills and apply them to the diff. It also tells the reviewer to read the repo's `REVIEW.md` when one exists. The reviewer fails the round on a concern or a critical finding from these, with the finding in the verdict. A task that changes only prose follows the writing rules instead. `defaults/prompts/reviewer.d/size.md` fails the round on a diff of more than 400 hand-written changed lines. It also fails the round on long if chains on strings, on tests that repeat setup, on a new slow test that a fast test can replace, and on `unslop` findings. `defaults/prompts/worker.d/skills.md` holds the matching worker rules: which skills to load at which step, the PR size limit, commits in a PR and test first. Every lagom factory reads `defaults/`, so its reviewer gets `code-standards.md` and `size.md`, and every worker gets `skills.md`.

## Commit shape

Each commit of a branch holds one logical change in its final form. Three prompt files apply the rule.

- `defaults/prompts/worker.d/commit-shape.md`: the worker folds a review or CI fix into the commit it fixes, with `git commit --fixup=<sha>` and `git rebase --autosquash -i <base>`. Before it reports done, it checks `git log --oneline <base>..HEAD`. A repo's own rule wins, such as `fixup!` commits in a comment task after a human review starts.
- `defaults/prompts/reviewer.d/code-standards.md`: the reviewer reads `git log <base>..HEAD`. It fails the round when a commit changes lines an earlier commit of the branch added, or when a message describes a review round. It names the commits to fold.
- `defaults/prompts/lead.d/commit-shape.md`: when the lead sends a CI failure or a flaw back with `sfy task feedback`, it names the commit that the fix belongs in and asks the worker to fold it there.

## Notifications

Only the main agent pings the operator. `defaults/config.toml` sets `preferredNotifChannel = "notifications_disabled"` in `[session_settings.worker]` and `[session_settings.reviewer]`, because each wait of a worker or reviewer would otherwise send a desktop notification. sfy writes these keys into the settings file of each session of that kind. The `lead` table has no notification key, so the main agent keeps its notifications.

## Attribution

Claude Code adds a `Co-Authored-By` trailer to commits and a `Generated with Claude Code` line to pull request descriptions. `defaults/config.toml` sets `includeCoAuthoredBy = false` in `[session_settings.lead]`, `[session_settings.worker]` and `[session_settings.reviewer]`. That setting turns off both the trailer and the line. It is the older flat key. The newer `attribution` setting is a nested table, and the sfy config loader accepts only flat keys in these tables. The worker pull request rules also tell workers to add no attribution lines.

## Sessions in Rex

The config works on macOS and Linux. Each template is one line that calls `bin/sfy-rex`, which holds all the Rex logic. The templates call it by `$HOME/.local/bin/sfy-rex`, because the sfy process may have a minimal `PATH`. `install.sh` links the script there. The script finds the Rex CLI with `command -v rex`, so a `rex` on the `PATH` wins (`/usr/local/bin/rex` on Linux). When the `PATH` has none, it uses the binary inside the Rex app bundle under `$HOME/Library/Application Support`. If neither exists, it prints `sfy-rex: rex not found; install it or add it to PATH` and exits 127. `sfy-rex which` prints the path it finds, and `machine/install.sh --check` uses it.

The Rex config starts each lead with Claude Code's [classic renderer](https://code.claude.com/docs/en/fullscreen.md), so that the lead's output stays in the scrollback of its pane.

Every factory's workers and reviewers share one Rex session, `tasks`. `sfy-rex` takes the factory's name from the `--factory` flag that sfy passes. Each agent is a window named `t<N>-<factory>` for a worker, so `worker-t48` of `acme` is `t48-acme`, and two factories can each run a task 48. A reviewer is `t<N>-<factory>-review`, and its rounds share one tab. Any other session name is the suffix, so `planner-t3` of `acme` is `t3-acme-planner`. An agent with a round, other than a reviewer, adds the round, so `planner-t3-1` of `acme` is `t3-acme-planner-1`. `--kind reviewer` marks a reviewer. With `--prefix` there is no kind, so the session name `review` marks a reviewer. The agent's pane carries the same label as its window. A name without `-t<N>` keeps the window `<factory>/<agent>`. One factory name can end in another's suffix, so `acme-review` with a worker and `acme` with a reviewer give the same tab `t5-acme-review` for task 5. Two such factories must not both run task 5.

- `start` creates `tasks` if it is missing, then opens the window with `rex window new --keep-open --focus=false` and labels its pane with `rex block rename`. A new session holds one placeholder window, `idle`, that runs `tail -f /dev/null`, so the session stays after the last worker window closes. A session that exists keeps its old placeholder `sfy-rex`. To rename it once, run `rex window rename -s tasks sfy-rex idle`, and the same for `leads` and `sfy`. `--focus=false` keeps the operator's view where it is when a worker starts. `start` refuses a window of the same name whose agent still runs, and it closes one whose agent has ended.
- `send`, `escape` and `alive` first read the window's panes with `rex block ls -s tasks -w <window> --json`. They then reach the pane with the agent's label by its block id alone, `-b <id>`. So a key never reaches another pane that the operator split off. A window with one pane needs no label. A window with several panes and none labelled gives an error and gets no key.
- Workers that started before the tab names stay in their window `<factory>/<agent>` of `tasks`, with the label `<agent>`, until they end. Each subcommand looks in the new window first and then in that one. `start` refuses a live agent in either window and closes a dead one.
- Workers that started before `tasks` existed stay where they are until they end: in the window `<prefix><agent>` of the old session `<prefix>agents`. `<prefix>` is everything before `worker-` or `review-` in the agent name, and a name without one used `sfy-agents`. Each subcommand looks in `tasks` first and then in that old window.
- `sfy-rex` never acts on a shared session through the old names. The default factory's sfy process had the old session `sfy`, so `alive` reports it as gone.
- Each template passes `--factory {factory} --agent {agent} --kind {kind}` before the name, and `sfy-rex` takes the window names from them instead of parsing the name. This needs a sfy with the feature `template-agent`. A call of `sfy-rex` without the flags prints the usage and exits with 64. `whoami` and `which` need no flags. `capture`, `keys`, `enter` and `panes` take `--prefix P` from `lagom-trust`, which reads it with `sfy config --json`, and every name is then a task. When `sfy config --json` fails or prints a document with a `version` other than 1, `lagom-trust` has no prefix, and `accept` stops with its pane error.
- Workers that start at once can not both create the session. `start` takes a lock file, `$HOME/.cache/sfy-rex/<session>-start.lock`, around the check and the create, and releases it before it opens the window. The lock is not in `$TMPDIR`, because the sfy processes of two factories may have different `TMPDIR` values but share one `HOME`. The shell creates the file with noclobber (`set -C`), so only one start wins. Each session has its own lock, so a start into one session never waits for a start into another. The lock is not `mkdir`, because two concurrent `mkdir` calls on one path both succeeded on the CI runner. A start that waits more than 10 seconds goes on without the lock, so a lock left by a killed start does not block workers. `sh test/start-race.sh` tests this.
- `stop` closes the window with every pane in it, also when its process has ended.
- For a task in `tasks`, `stop` also closes the windows of the same agent in the older places. On the default factory's old name `sfy`, it prints `sfy-rex stop: sfy is a shared session, so stop leaves it running` and exits 1. Never run `rex kill tasks` or `rex kill leads` by hand: it ends every agent of every factory in that session.
- Worker windows start with `--keep-open`. When the command exits, the window stays open and shows the last output, so an error at start stays readable. `alive` reports the agent as gone. Rex answers `rex block call ... process` with a `child` object for a live window, and with a `last_exit` object and no `child` for a dead one. A missing window answers "not found". `alive` exits 0 for a live child, 1 for a dead or missing window, and 2 for any other reply. `stop` is the only thing that removes the window. The saved replies are in `test/process-*`.
- `sfy-rex` recognizes the lead and the sfy process by the `--kind` flag: `lead` and `process`.
- A lead that sfy starts, such as after `sfy restart`, is the window `<factory>` in the shared session `leads`, and its pane carries the label `<factory>`, so the operator can tell the lead tabs apart. A lead that started with an older label still resolves: each subcommand looks for `<factory>` first, then for `<factory> lead`, and then for `lead`. `start`, `send`, `escape`, `alive` and `stop` treat that window as they treat a task's window, so keys reach the lead's pane even when another pane has focus. A lead that started before `leads` existed stays in its own session, such as `<prefix>lead`, until it ends. Each subcommand looks in `leads` first and then in that session.
- The sfy process is the window `<factory>` in the shared session `sfy`, and its pane carries the label `sfy`. `start`, `alive` and `stop` treat it as they treat a lead's window. A process that started before `sfy` existed stays in its own session, `<prefix>sfy`, until it ends. The default factory has no prefix, so its old session is `sfy`, the shared session. `sfy-rex` never acts on that old session: `alive` and `send` find nothing, and `stop` leaves it running. `escape` refuses the sfy process, in both forms, with exit 64 before any rex call.
- A lead that runs in your own pane is not moved. sfy passes its address, which `whoami` prints, back as the name.
- `whoami` prints the lead's pane, `block:<uuid>` from `$REX_BLOCK`. `send` and `alive` reach that pane with `-b`, whatever pane has focus. `stop` closes only that pane with `rex block close` and never kills the session, because the lead may run in the operator's own session. `escape` presses Escape in that pane only, so `sfy lead interrupt` can stop the lead's turn. `escape` refuses a `session:<uuid>` address with exit 64, because a session may hold other panes.
- Without `$REX_BLOCK`, `whoami` prints the session, `session:<uuid>`, and `send` and `alive` scope it with `-s`. A factory registered before the pane address also holds that form. `stop` first runs `rex block ls -s <session> -q`. It kills the session only when the listing shows one pane. Otherwise it prints `sfy-rex stop: <session> holds other panes, so stop leaves it running` and exits 1. The names that sfy gives its own sessions keep `rex kill` with no listing, because those sessions hold only the lead or the sfy process.
- There is no `show` template. Folding one shared session with `session.collapse` would hide every window, so the session stays as Rex shows it.

An old agents session keeps its placeholder window after its last worker ends. Remove it by hand once it holds nothing else. List its windows, and when the list shows only `sfy-rex`, kill it:

```sh
rex window ls -s <prefix>agents
rex kill <prefix>agents
```

### Main agent layout

`show_lead` opens two panes beside the main agent. `notes.md` goes to the right and `status.md` goes above. Both files come from the running factory's state folder, for example `~/.sfy/factories/app`. `machine/rex.toml` passes it as `show-main {home}`, and `SFY_HOME`, which sfy sets for every template command, is the second source. With neither, `show-main` prints an error and exits 1 instead of falling back to `~/.sfy`, so two factories at once each show their own files. Each pane runs `~/.local/bin/mdwatch` on the file when it exists, and focus stays on the main agent. `bin/mdwatch` renders the file with `glow` into a temp file and shows it in `less`, so the view starts at the top. When the modification time, the size or the pane width changes, a watcher ends `less` with `pkill -P` and the script renders again. A change shows within 5 seconds, and `mdwatch` ends when the folder of its file is gone. It works with GNU and BSD `stat` and `pkill`, and it renders with `cat` when `glow` is missing. Links show only their text. `glow` prints every URL after the link text, so `mdwatch` first rewrites reference links and inline links into their text between two zero-width markers and drops the definition lines. Code spans, fenced code and images stay as they are. After `glow` runs, each marker pair becomes an OSC 8 hyperlink to the URL, so the text is clickable and the URL stays hidden. The markers have zero width, so a long URL never changes where `glow` wraps a line. A link that wraps closes at the end of its line and opens again on the next. Bare URLs in the text stay as they are. `mdwatch --render FILE` prints one render to stdout, and the tests use it. The terminal must support OSC 8, and `less` 581 or newer passes it through with `-R`. `install.sh` links it into `~/.local/bin`, and `machine/install.sh` installs nothing, but its `--check` run prints a note when `glow` is missing. Without mdwatch, each pane runs `sh -c 'while :; do clear; cat "$1"; sleep 2; done' sh FILE`, which redraws the file every 2 seconds. The labels and the check against a second pair of panes stay the same.

- The template splits `$REX_BLOCK`, or the session's focused block when `$REX_BLOCK` is unset. It does nothing when neither `$REX_BLOCK` nor `$REX_SESSION` is set.
- The state folder is the `{home}` argument, then `$SFY_HOME`. With neither, `show-main` prints an error and exits 1, with no `~/.sfy` fallback.
- Each pane gets a label, `notes` and `status`, through `rex split --label`. Before it splits, the template runs `rex block ls` with the same scope as the split (`-b "$REX_BLOCK"`, or `-s "$REX_SESSION"` when only the session is set) and `--json`, and searches the output for each label with `case`. A pane that already has its label, or the older label `sfy-notes` or `sfy-status`, is not opened again, so a second run adds nothing. If `block ls` fails, the template exits non-zero and opens no panes, so a failed check never duplicates them. The template does not use jq.

Run `sh test/show_main.sh` to test this against a fake `rex` and `test/block-ls.json`, a reply from `rex block ls -s sfy-main --json` (rex 0.1.0 beta) with the ids replaced.

Run `sh test/names.sh` to test the `alive` exit codes and the Rex lookup. It calls `bin/sfy-rex` directly with a fake `rex` on the `PATH` and checks the calls for leads, `sfy`, prefixed names and workers, each with the flags that sfy passes. It checks that a call without the flags exits with 64. It also checks `capture`, `enter` and `panes`.

## Folder trust

Claude Code shows a trust dialog the first time it runs in a folder it has not seen. sfy marks the folder as trusted before each worker and reviewer starts, so an agent shows the dialog only when that write fails. It then waits until someone accepts the dialog. [docs/claude-trust.md](docs/claude-trust.md) explains the rules and which folders sfy trusts.

`bin/lagom-trust` works on the factory in `SFY_HOME`. `install.sh` links it to `~/.local/bin/lagom-trust`. Its commands mark folders as trusted, tell whether a folder is trusted, or find and accept a dialog that already shows.

### Mark folders as trusted

Trust is a security choice. A trusted folder can run hooks, MCP servers and settings from its `.claude` folder without a question. sfy trusts the repo of each task without asking, so give a factory only repos whose content you trust. You normally need neither command below, and nothing in lagom-factory runs them for you.

- `lagom-trust sync [--config FILE]` marks every folder of the factory: the repo of each task in `<sfy_home>/tasks/*/task.md`, archived ones too, each git repo under `<sfy_home>/repos`, the main checkout of each worktree under `<sfy_home>/work`, and `<sfy_home>/work` itself. It skips a task's repo path that no longer exists, with a note on stderr. It also skips a folder whose git links do not match its repo, with the note `lagom-trust: skipped <dir>: its git link does not match its repo`, and marks the other folders.
- `lagom-trust add REPO [--config FILE]` marks one repo. For a worktree it marks the main checkout. For a folder outside git, a submodule or a bare repo it marks the folder. It refuses a folder whose git links do not match its repo.

Both commands run git with fixed settings that turn off hooks, credential helpers and the other programs git can start. [docs/claude-trust.md](docs/claude-trust.md#how-lagom-trust-reads-a-repo) explains how they check a repo's git links.

Both commands set `projects.<folder>.hasTrustDialogAccepted` to `true` in Claude Code's config file and keep every other key. The file is the `--config` value, then `$LAGOM_TRUST_CONFIG`, then `.claude.json` in `$CLAUDE_CONFIG_DIR` or `$HOME`. Before they write, both commands take the lock that Claude Code and sfy take on that file, the folder `<config>.lock`. While another process holds the lock, they try again for 20 seconds. `LAGOM_TRUST_LOCK_WAIT` sets another number of whole seconds, which the tests use. They never remove a lock that they did not make, however old. They write a temporary file next to the config and rename it over the config. When the config changes while they work, they start again. A run that marks nothing new takes no lock and leaves the file as it was. They print `trusted: FOLDER` for each new mark and `ok: FOLDER is trusted` when nothing changed. They need `jq`. They exit 0 on success, 1 when the config is not valid JSON, cannot be written or keeps changing, when another process keeps the lock, or when `REPO` does not exist or its git links do not match its repo, and 64 on a usage error. `sync` also exits 64 when `SFY_HOME` is not set or not a folder.

### Ask whether a folder is trusted

`lagom-trust check FOLDER [--config FILE]` tells whether Claude Code trusts `FOLDER`. It answers for the folder that Claude Code would ask about, which is the folder that `add` marks. A mark on a parent folder covers a folder outside git, but never a git repo. It reads the same config file as `add`, and a file that does not exist means that no folder is trusted. It writes nothing, takes no lock and needs `jq`. It prints one line, `trusted: FOLDER` or `not trusted: FOLDER`.

| Code | Meaning |
| --- | --- |
| 0 | Claude Code trusts the folder. |
| 1 | No answer: `FOLDER` does not exist, its git links do not match its repo, the config file cannot be read or is not valid JSON, or `jq` is missing. A line on stderr says which. |
| 5 | Claude Code does not trust the folder. |
| 64 | Usage error. An unknown command exits with this code too. |

### Accept a dialog that shows

A web UI or a script can call these two commands. Both find the agents of the factory in the `agents` of each task in `<sfy_home>/status.json`, which needs `jq`. Archived tasks are not in that file, so their agents are left out. A missing file, or one with another `version` than 1, gives no agents and one line on stderr. The main agent and the sfy process are left out, because their panes are the operator's own. Both read the multiplexer from `--multiplexer rex|tmux`, then from `sfy config --json`, and default to `rex`.

The commands ask an adapter where an agent's pane is, so they keep no rule of their own. `bin/sfy-rex` is the Rex adapter and `bin/sfy-tmux` is the tmux adapter. Both take `capture --prefix P AGENT`, which prints the screen of the pane, `keys --prefix P AGENT KEY...`, which presses keys in it, `type --prefix P AGENT TEXT`, which types a text in it, `paste --prefix P AGENT TEXT`, which pastes a text in it, `enter --prefix P AGENT`, which presses Enter in it, and `panes --prefix P AGENT...`. `lagom-trust` finds both next to the real file of the script, so a `git pull` is enough to get `sfy-tmux`. With Rex, `capture` uses `rex capture --unwrap --trim`. It looks in `tasks` first and then in the old window `<prefix>agents`. It exits 1 when the agent has no pane, and 2 when it cannot tell which pane it is. With tmux, the pane is the active pane of the tmux session `<prefix><agent>`, captured with `tmux capture-pane -p -J`.

The commands treat a pane as showing the dialog when its last 40 lines hold the dialog's question, then a folder line, then the options. The dialog has these known wordings:

| Question | A dialog counts when |
| --- | --- |
| "Do you trust the files in this folder?" | The cursor is on option 1, "Yes". |
| "Accessing workspace:" | The cursor is on option 1, "Yes". |
| "Trust this repository?" | The cursor is on "No, exit" or on "Yes, I trust this repository". |
| "Trust this folder?" | The cursor is on "No, exit" or on "Yes, I trust this folder". |

The "Trust this repository?" and "Trust this folder?" dialogs start with the cursor on "No, exit", where Enter would end the agent. A call of `accept` is the yes of the person who calls it, so `accept` moves the cursor itself. A long folder wraps over several lines of these dialogs, and the commands join them.

`lagom-trust pending [--json] [--multiplexer rex|tmux]` lists each agent whose pane shows the dialog. It lists the panes once, with `sfy-rex panes`, which runs `rex window ls --json` for `tasks` and then for each old agents session, or with `tmux list-sessions`. Then it captures only the agents that have a pane, so the folders of agents that ended cost no call. A failed listing counts as no pane. Without `--multiplexer`, `pending` asks `sfy config` for the multiplexer. The text output has one line per agent, the agent name and the folder with a tab between them. The `--json` output is one array on one line, empty when no agent waits:

```json
[{"agent":"worker-t3","folder":"/home/user/src/example-repo"}]
```

`pending` exits 0, also when no agent waits. It exits 64 on a usage error or a missing `SFY_HOME`, and 3 when it cannot find Rex.

`lagom-trust accept AGENT FOLDER [--multiplexer rex|tmux]` captures the agent's pane again. It sends one Enter to that pane only when the dialog still shows, names `FOLDER` exactly and has the cursor on "Yes". Pass the folder as `pending` printed it. It prints `accepted: AGENT FOLDER` on success. Each refusal prints a short reason on stderr.

With one of these two dialogs on "No, exit", `accept` first sends one down key to the pane. Then it captures the pane up to 5 times, with a pause of 0.2 seconds before each capture. It sends Enter only when a capture shows that dialog for `FOLDER` with the cursor on yes. Otherwise it sends nothing more and says `the cursor of AGENT did not move to yes`. It stops capturing early when the multiplexer is slow, so that the call ends before a caller's time limit. It sends no other input and touches no other pane.

Only a person accepts trust. `accept` refuses with `a person accepts trust, not an agent` when `SFY_AGENT` is set, and sfy sets it in every session of an agent. This guards against a mistake and is no security boundary, because an agent can unset the variable.

The exit codes:

| Code | Meaning |
| --- | --- |
| 0 | The dialog showed for `FOLDER`, and the command sent Enter. |
| 1 | Refused: an agent called, the pane shows no dialog, the dialog names another folder, or the cursor did not move to "Yes". |
| 2 | Refused: `AGENT` is not a worker or reviewer of this factory. |
| 3 | The multiplexer failed: the pane is missing, the capture failed, the key did not reach the pane, or Rex is not found. |
| 64 | Usage error, or `SFY_HOME` is not set or not a folder. |

`lagom-trust detect` reads a captured screen on stdin and prints the folder of its dialog. It exits 0 when a dialog counts, as the table above says, and 1 when none does. The tests use it.

Run `sh test/trust.sh` to test the commands. It runs the detector on the screens in `test/fixtures/trust`, runs `pending` and `accept` against a fake `rex` and a fake `tmux`, and runs `sync`, `add` and `check` against a scratch config file. The screens are written by hand, because the worker that wrote them could not capture a live pane. The live dialog test has not run.

## lagom-lead

`bin/lagom-lead` gives an outside program the screen of the lead's pane, or of the pane of an agent of a task, and lets it type there. It also finds the agents that wait at a question. So only lagom-factory knows where a pane lives. It works on the factory in `SFY_HOME`, which it needs like `lagom-trust`. It needs `jq` too. `install.sh` links it to `~/.local/bin/lagom-lead`. Each command except `question` and [`login`](#log-in-without-a-factory) needs `SFY_HOME` and takes `--multiplexer rex|tmux`. Without that flag, `lagom-lead` asks `sfy config --json`, then uses rex.

The lead's pane is the address in `<sfy_home>/sessions/lead/address` when that file exists. Otherwise it is `<session_prefix>lead`, with the prefix from `sfy config --json`. With Rex, the lead's window is named after the folder of `SFY_HOME`. `lagom-lead` reaches the pane through `sfy-rex` or `sfy-tmux`.

`capture`, `keys`, `type` and `paste` take `--agent NAME` right after the command name, such as `lagom-lead keys --agent worker-t3 enter`. It then acts on the pane of that agent and not on the lead's. `NAME` must be a worker, a reviewer or a planner that a task lists in `<sfy_home>/status.json`, so the sfy process and archived tasks are out of reach. The command needs the prefix from `sfy config --json`. With Rex, the pane of `worker-t3` in the factory `acme` is in the window `t3-acme` of `tasks`. The pane of `review-t3-1` is in `t3-acme-review`, and the pane of `planner-t3` is in `t3-acme-planner`. With tmux, the pane is the active pane of the session `<prefix><agent>`.

A person answers an agent's terminal, not an agent. `keys`, `type` and `paste` with `--agent` refuse with `a person answers an agent's terminal, not an agent` when `SFY_AGENT` is set, and sfy sets it in every session of an agent. This guards against a habit and is no lock, because an agent can unset the variable.

Only a person [logs in](#log-in-without-a-factory), not an agent. `login start`, `login keys`, `login type` and `login paste` refuse with `a person logs in, not an agent` when `SFY_AGENT` is set. `login capture` does not refuse an agent, but an agent must not read the screen of a login either, because it can show a one-time code.

- `lagom-lead capture [--lines N]` prints the last `N` lines of the pane as plain text. `N` is 200 by default and at most 2000.
- `lagom-lead keys KEY...` presses at most 16 keys: `enter`, `escape`, `tab`, `shift+tab`, `up`, `down`, `left`, `right`, `backspace`, `pageup`, `pagedown` or `ctrl+c`.
- `lagom-lead type TEXT` types one line of text and presses no Enter. The text has at most 4096 bytes. It refuses an empty text and any control character, a newline, a tab and ESC included. A newline is a key, so send Enter with `keys enter`.
- `lagom-lead paste TEXT` puts a text in the pane as one bracketed paste and presses no Enter. The text has at most 4096 bytes and may hold newlines and tabs. It refuses an empty text and any other control character, a carriage return and ESC included. With tmux, the pane gets the paste markers only when its program has asked for bracketed paste.

`type`, `paste` and `keys` act at once, whatever the pane shows, and they do not wait for an idle prompt. No error message holds a key, a text or a screen.

`lagom-lead questions [--json] [--multiplexer rex|tmux] AGENT...` prints each `AGENT` that a task lists in `<sfy_home>/status.json`, that has a pane and whose screen shows a question. It takes at most 64 agents and presses no key. The text output has one agent per line. The `--json` output is one array on one line, empty when no agent waits:

```json
[{"agent":"worker-t3"}]
```

`lagom-lead question` reads a screen on stdin and succeeds when it shows a question. It drops the blank lines at the end. A screen shows a question in two cases:

- One of the last 12 lines holds "enter to confirm" or "esc to cancel", in any case.
- One of the last 40 lines starts with `❯` and a number with a dot. Spaces and box characters may come before the `❯`.

One `questions` call lists the panes once. Then it captures only the named agents that have a pane, so an agent that ended costs no capture call. A capture that fails counts as no question. So does a factory without a prefix from `sfy config --json`, because no pane is in reach.

### Log in without a factory

`lagom-lead login` runs a login pane, where a person logs in to an agent program on a machine that may have no factory yet. It needs no `SFY_HOME`, `sfy` or `jq`, and it uses tmux only. The pane is the tmux session `sfy-web-login-<harness>`. `<harness>` names the agent program: a lower-case letter and then at most 31 lower-case letters, digits or hyphens.

- `lagom-lead login start <harness> -- <word>...` runs the words in a new session, in your home folder and without the `SFY_*` variables. Each word arrives as you give it, and no shell reads it. It refuses when the session of that name runs.
- `lagom-lead login capture <harness> [--lines N]`, `login keys <harness> KEY...`, `login type <harness> TEXT` and `login paste <harness> TEXT` work as the commands above do, with the same limits and checks.
- `lagom-lead login state <harness>` exits 0 while the session runs and 3 when it does not.
- `lagom-lead login stop <harness>` ends the session. It exits 0 also when no session runs.

When the words end, the session ends and you can no longer capture its screen. No `login` command writes the screen or the text to a log or a file.

### Exit codes

| Exit code | Meaning |
| --- | --- |
| 0 | Done. `questions` exits 0 also when no agent waits. |
| 1 | Refused: an agent called `keys`, `type` or `paste` with `--agent`, or `login start`, `login keys`, `login type` or `login paste`. Also when `login start` finds the session running. For `question`: the screen shows no question. |
| 2 | Refused: no task lists the agent of `--agent`. |
| 3 | The multiplexer failed, the pane is missing, or `--agent` has no prefix from `sfy config --json`. For `login state`: the session does not run. |
| 64 | Usage error, a refused argument, or `SFY_HOME` is not set or not a folder. |
| 69 | `login` found no tmux. |

Run `sh test/lead.sh` to test the command against a fake `rex`, a fake `tmux` and a fake `sfy`.

## lagom-status

`bin/lagom-status` prints one page on the true state of the factory in `SFY_HOME`. `defaults/prompts/lead.d/status.md` tells the lead to run it at each start of a conversation and after a conversation was shortened, and to trust it over `notes.md`. The command takes no argument and changes nothing. It needs `jq`, `perl`, `git` and `gh`, and `install.sh` links it to `~/.local/bin/lagom-status`.

The page has these parts. Each part shows at most 10 lines, then `and N more`.

- **Waits for the operator:** the first heading of each element of `<sfy_home>/canvas.html` that has `data-need` and not the class `done`. A factory without a canvas has no such part.
- **Tasks:** the tasks of `<sfy_home>/status.json` that are blocked or escalated, approved, in review or working, then the number of queued tasks. The heading names the time of the last change of that file. It also says when `sfy` does not run.
- **Open pull requests:** the open pull requests of the repos of those tasks, with the state of their checks. One `gh pr list` call reads each repo. A line says `behind` when GitHub reports the branch as behind. GitHub reports that only for some repos, such as one that requires an up-to-date branch before a merge. So a line without `behind` does not mean that the branch is up to date.
- **Versions:** the first line that `sfy`, `gh` and `claude` each print for `--version`. A program that is not installed has no line.

A source that cannot be read gives a line that says which one and why. Each call of `sfy`, `gh` or `claude` ends after 5 seconds, and runs without a shell, in the folder `/`, with an empty standard input. The command exits with 0 when it printed the page, and with 64 on an argument or when `SFY_HOME` is not set or not a folder. Run `sh test/status.sh` to test it against a fake `sfy`, `gh` and `claude`.

`[session_rules.lead]` in `defaults/config.toml` lets the lead run `lagom-status` without a prompt. A factory with its own `allow` list for the lead replaces the default list, so add `"Bash(lagom-status)"` to it.

## Plan first

Every factory runs a task that changes a repo in two steps. `defaults/prompts/lead.d/plan-first.md` tells the main agent how, and it names the plan model. That file is the one place to change the model.

1. A plan task with `## Model` set to the plan model and no `## Repo`. The planner clones the repo, reads it and writes `plan.md`. A public repo is cloned blobless from its url. For a private repo the planner cannot log in, so the main agent first clones it into `plan-repos/<repo>` in the factory folder, or updates that clone with `git pull --ff-only`, and names the path in the Description. The planner clones from that path with `--no-hardlinks`. Step 3 deletes the planner's clone only, never `plan-repos/`. Before the design, the plan has a section "Existing solutions" on what already solves the problem. The plan names what changes: files and functions in a code repo, pages and sections in a docs repo. It also holds the checks, the order of commits, the risks and the open questions. The plan splits the work into vertical slices, and each slice is one PR. `defaults/prompts/worker.d/plan-tasks.md` holds the planner's rules. It writes `plan.md` only, changes nothing, pushes nothing and lists undecided points as open questions.
2. The reviewer judges whether the plan is sketched enough, with `defaults/prompts/reviewer.d/plan-tasks.md`. A failed review sends it back to the planner.
3. When the plan task is approved, the main agent reads `plan.md` and asks the operator about open questions that are the operator's to decide.
4. The main agent creates one implementation task per slice with `## Repo`, `## Type`, no `## Model` and the slice in its Description. A slice that builds on other slices names them in `## After`.

The main agent skips the plan task for trivial changes (a one-line config change, a typo, a rebase, a prompt edit) and for tasks with no repo, such as research. The flow needs the `## Model` and `## After` task sections of simple-factory.

## Install

Follow [Getting started](#getting-started) for the order.

The links and the `bases` files use absolute paths. After a move of the clone, change the folder in the `with` line, and delete the old line from each `~/.sfy/factories/*/bases`, because sfy refuses a missing folder. Then run `./install.sh` again, or `./install.sh --rex` with Rex. In the folder of each lagom factory, run `sfy up --with <clone>/defaults`, then `sfy restart`.

`install.sh` links `bin/mdwatch`, `bin/sfy-rex`, `bin/lagom-trust`, `bin/lagom-lead` and `bin/lagom-status` into `~/.local/bin`. With `--rex`, it also links `machine/rex.toml` into `~/.sfy/config.d/50-lagom-rex.toml`. It writes no prompt file into `~/.sfy`, because each lagom factory reads `defaults/` through its `bases` file. Without `--with`, it writes no `config.toml` and prints the `with` line for you to add. The script also removes group and other write access from `defaults/`, because sfy refuses a base folder that others can write. If a target exists and is not the right link, the script moves it to `<target>.bak` and says so. The script takes an optional home folder to install into, after the flags. It defaults to `$HOME`. Running the script twice changes nothing the second time.

With `--with`, the script writes the `with` line itself, with the absolute path of `defaults/`, as the first line of `~/.sfy/config.toml`. It creates the file with mode 0600 when there is none. It removes group and other write access from `~/.sfy` and from the file, because sfy skips a `~/.sfy` that others can write. A `with` list that names the folder stays as it is. After a write, the script runs `sfy config`. When that fails, the script puts the old file back.

| Command | Exit code |
| --- | --- |
| `./install.sh --with` | 0: the `with` list names the folder. 3: the file has a `with` list without it, so add the folder to the list. 4: `sfy config` failed after the write, and the file is as before. |
| `./install.sh --with --check` | Writes nothing and prints one line. 0: `with: listed`. 5: `with: absent`, so `--with` would write the line. 3: `with: own-list`. |
| `./install.sh --without` | 0: done, see [Remove lfy](#remove-lfy). 4: `sfy config` failed after the write, and the file is as before. |

## Set up a machine

`machine/install.sh` sets up a machine, and [docs/new-machine.md](docs/new-machine.md) and [Getting started](#getting-started) say when to run it.

### What it installs

- No helper tools. `mdwatch` renders with glow when glow is on the `PATH`, and with `cat` otherwise. lagom-factory installs no language toolchain or linter. Install those with your own setup after this script.
- Skills from [agent-workflow](https://github.com/JacobJNilsson/agent-workflow). These are not the skills of `defaults/skills/`, which need no install. The script links each skill folder of a checkout into `~/.claude/skills/<name>` and links `git-why` into `~/.local/bin`. It leaves other entries in `~/.claude/skills/` alone, and it replaces a link that points into the old `machine/skills/` folder.
- With `--slice`, on Linux with systemd, a low-priority CPU slice for every worker, reviewer and Check. See [Run agents in a low-priority slice](#run-agents-in-a-low-priority-slice).
- With `--slice`, on Linux with systemd, a drop-in that gives `rex.service` more CPU weight. See [Give the Rex service more CPU](#give-the-rex-service-more-cpu).
- A Rex config that turns off Rex's Claude resume rule. See [Keep Rex from resuming Claude](#keep-rex-from-resuming-claude).
- Rules for sfy agents in `defaults/prompts/worker.d/github.md`, `defaults/prompts/reviewer.d/github.md` and `defaults/prompts/shared/writing.md`. Only a lagom factory reads `defaults/`, so only its agents get them. They forbid comments on PRs and issues, forbid PR state changes outside the pull request flow, and require the technical-writing and unslop skills for all lasting text.

### Run it

```sh
machine/install.sh
```

Then run the root `./install.sh`, or `./install.sh --rex` with Rex, and restart sfy.

Flags: `--check` installs nothing, prints each missing item with its fix, and exits 1 when anything is missing. It also reports the links that the root `./install.sh` makes: the commands in `~/.local/bin`, and with Rex the templates in `~/.sfy/config.d`. So run `./install.sh --rex` before `--check` on a new machine. `--multiplexer rex|tmux` picks which terminal tool `--check` looks for, and it defaults to `rex`. `--no-tools` does nothing and stays so old commands run. `--no-skills` skips the skill links. `--skills-repo DIR` names the agent-workflow checkout. The `SKILLS_REPO` env var does the same, and the default is `~/.local/share/agent-workflow`. When the checkout is missing, the script prints `git clone https://github.com/JacobJNilsson/agent-workflow.git DIR` and skips the skills. `--clone-skills` makes it run that clone instead. The repo is private. A machine whose GitHub login cannot read it gets no skills: the script says so and goes on. On such a machine, pass `--skills-repo DIR` for a checkout elsewhere, or `--no-skills`. `--slice` adds the slice and the Rex drop-in, and with `--check` it adds their rows. `--no-slice` does nothing and stays so old commands run. A folder argument installs into that home instead of `$HOME`, for example `machine/install.sh --no-tools /tmp/test-home`.

Running it twice is safe. A skill link that already points at the right folder changes nothing. A different file at a skill path moves to `<path>.bak`.

### Run agents in a low-priority slice

On Linux, `machine/install.sh --slice` makes sfy start every worker, reviewer and Check in the systemd user slice `sfy-agents.slice`. The lead and the sfy process keep their priority. It needs systemd 254 or newer.

The script runs these steps last and stops at the first failure:

1. It links `bin/sfy-slice` to `~/.local/bin/sfy-slice`, and `machine/systemd/sfy.slice` and `machine/systemd/sfy-agents.slice` into `~/.config/systemd/user/`.
2. It runs `systemctl --user daemon-reload` and checks that both units load.
3. It runs `sfy-slice cat /proc/self/cgroup` and checks that the command ran in `sfy-agents.slice`.
4. It runs `sfy config` against a temporary home that sets `agent_prefix`, to check that sfy accepts the key.
5. It links `machine/agents.toml` to `~/.sfy/config.d/60-lagom-agents.toml`. That file sets `agent_prefix = ["~/.local/bin/sfy-slice"]`.

A failure prints `error: agents do not run in the slice:` with the failed step, and the script exits 1 without the config link. The script skips the slice on macOS, without `systemctl`, and for a home other than `$HOME`, because the user manager reads units only from `$HOME`.

After the install, run `sfy restart` in each factory. Running agents stay where they are until their factory restarts.

`bin/sfy-slice` sets `XDG_RUNTIME_DIR` to `/run/user/<uid>` when it is unset, then execs `systemd-run --user --scope` with `--expand-environment=no`. The command keeps the pid that sfy started. Without a user bus, the script exits 69 and runs nothing. Run `loginctl enable-linger` so the bus exists without a login.

`sfy.slice` has `CPUWeight=10`. `sfy-agents.slice` sits inside it, with `CPUWeight=10` and `MemoryHigh=50%`. Weights only compare siblings, so the parent's weight against `app.slice` (weight 100) does the work. When both want all the CPU, the agents get about 9 percent of the user manager's share. Above half the RAM, the kernel slows the agents down. It does not kill them, and no `MemoryMax` applies. When Rex runs in a login session, the weights do not put agents below it. The user manager as a whole and each session scope still compete 1 to 1. When Rex runs as `rex.service`, it competes with the agents through `app.slice`. See [Give the Rex service more CPU](#give-the-rex-service-more-cpu). Checks may need a longer `check_timeout` on a busy machine.

`machine/install.sh --check --slice` reports `agents do not run in sfy-agents.slice` when `systemctl` exists and the config link is missing, a unit does not load, `sfy-slice` runs a command outside `sfy-agents.slice`, or `sfy config` refuses `agent_prefix`. It runs the same probes as the install.

To undo the slice, remove the config link first, so no agent start needs the script:

```sh
rm ~/.sfy/config.d/60-lagom-agents.toml
# restart each factory, then:
rm ~/.local/bin/sfy-slice ~/.config/systemd/user/sfy.slice ~/.config/systemd/user/sfy-agents.slice
systemctl --user daemon-reload
```

Later installs without `--slice` leave them out.

### Give the Rex service more CPU

`rex server install` runs the Rex server as the systemd user service `rex.service`. The leads then run in that service's panes. On Linux, `machine/install.sh --slice` links `machine/systemd/rex.service.d/50-lagom.conf` to `~/.config/systemd/user/rex.service.d/50-lagom.conf`. The drop-in sets `Slice=app.slice` and `CPUWeight=200`. The script runs this step after the slice steps, and it skips the same cases.

The tree under `user@<uid>.service` then looks like this:

```text
app.slice                    CPUWeight=100
  rex.service                CPUWeight=200
    server/                  the Rex server
    terminal-<id>/           a lead, or any other pane
  other user services
sfy.slice                    CPUWeight=10
  sfy-agents.slice           CPUWeight=10
    run-*.scope              one worker, reviewer or Check
```

`app.slice` against `sfy.slice` decides the agents' share. When both want all the CPU, `app.slice` gets about 91 percent of their combined share. The weight 200 puts Rex ahead of the other units in `app.slice`. A command that runs in a Rex pane without `sfy-slice`, such as a build in a shell, competes as part of Rex.

The script runs `systemctl --user daemon-reload` after the link. This step never runs `rex`, and it never starts, stops or restarts a unit. When `rex.service` is not loaded, the script prints that the weight applies after `rex server install`, and succeeds. When `rex.service` is loaded without the drop-in, the script prints `error: the Rex weight does not apply:` and exits 1. A running Rex server keeps its cgroup until it restarts as `rex.service`.

`machine/install.sh --check --slice` reports `rex.service lacks the CPU weight drop-in` when `rex.service` is loaded without the drop-in.

To undo the weight, remove the drop-in:

```sh
rm ~/.config/systemd/user/rex.service.d/50-lagom.conf
systemctl --user daemon-reload
```

Later installs without `--slice` leave the drop-in and the slice out.

### Keep Rex from resuming Claude

Rex can restore its panes after a restart and resume Claude Code in them. sfy starts and resumes every lead, worker and reviewer itself. A Claude session that Rex resumes on its own could start a lead twice, or run an agent outside sfy and outside `sfy-agents.slice`. So `machine/install.sh` turns off Rex's Claude resume rule with `rex.set("resume.trust.claude", false)`. Rex still restores its layouts, with a shell in each pane that held Claude.

This also stops Rex from resuming your own Claude sessions in Rex on this machine. After a restart, run `claude --resume` in the pane yourself.

The script runs these steps last, on macOS and Linux:

1. It finds the Rex CLI the way `bin/sfy-rex which` does. Without one, it prints `skipped:` and changes nothing.
2. It runs `rex config check machine/rex/lagom.lua`. A Rex without resume rules has no `rex.set` and rejects the file. That Rex cannot resume Claude either, so the script prints one `note:` line and leaves `~/.config/rex` as it is. After a Rex upgrade, the next install does the steps below.
3. It links `machine/rex/lagom.lua` to `~/.config/rex/lagom.lua`.
4. It adds this block at the end of `~/.config/rex/init.lua`:

   ```lua
   -- BEGIN lagom-factory: machine/install.sh writes this block
   require("lagom")
   -- END lagom-factory
   ```

A later install replaces only the lines between the two markers, in place. Your own lines in `init.lua` stay as they are, and a symlinked `init.lua` stays a link. When `init.lua` holds the begin marker without the end marker, the script prints an error and exits 1 without a change.

`machine/install.sh --check` runs `rex config check` on `~/.config/rex/init.lua` and reports `Rex can resume Claude sessions on its own` unless the output lists the Claude rule as removed. For a Rex without resume rules, it prints a note and counts the row as ok. `--multiplexer tmux` skips the row.

To undo it, delete the block from `~/.config/rex/init.lua` and remove `~/.config/rex/lagom.lua`. Later installs add the block again.

## Root helper

`machine/root/sfy-root-apt` installs or removes one apt package as root. It takes `install PACKAGE` or `remove PACKAGE`, and no other input.

- `PACKAGE` must be a line of `/etc/sfy-root/apt-allow`. The helper refuses unless root owns the file and its folder and only root can write them.
- `install` refuses a package that is installed. It adds the name to `/var/lib/sfy-root/installed`, then runs `apt-get install -y --no-install-recommends`.
- `remove` takes only a name in `/var/lib/sfy-root/installed`. It runs `apt-get remove -y`, and it drops the name when the package is no longer installed. A failed install also leaves the name there, so `remove` can then remove a package that you installed later under that name.
- The last line of output is `PACKAGE: <old state> -> <new state>`. The helper also writes that line to the system log with the tag `sfy-root-apt`.

`apt-get` changes other packages too, whether the list names them or not. `install` adds dependencies and can remove packages that conflict. `remove` also removes every package that depends on the named one, including packages that you installed.

To install the helper, run these commands once from the clone, on Linux with apt. `machine/root/sudoers` lets the user `ubuntu` run the helper through `sudo` without a password. If your user has another name, change it in that file first.

```sh
sudo install -o root -g root -m 0755 machine/root/sfy-root-apt /usr/local/sbin/sfy-root-apt
sudo install -d -o root -g root -m 0755 /etc/sfy-root /var/lib/sfy-root
printf '%s\n' gh jq tmux glow | sudo tee /etc/sfy-root/apt-allow
sudo install -o root -g root -m 0440 machine/root/sudoers /etc/sudoers.d/sfy-root-apt
sudo visudo -c
```

A `git pull` does not change the installed helper. Run the first command again after the helper changes.

## Factories made by lfy

`lfy` is the older name of lagom-factory and of its command `bin/lfy`, which runs sfy with these defaults. `install.sh` keeps that link where `~/.local/bin/lfy` exists. Factories that it made need no change, because plain `sfy` in their folder finds them when the folder has no other factory.

## Remove lfy

You can remove lagom-factory's settings at two levels. The clone and the command links stay after both, so `lagom-lead`, `lagom-trust` and `lagom-status` still work.

### Stop using the defaults for new factories

Run this in the clone:

```sh
./install.sh --without
```

The script removes `~/.local/bin/lfy` when it links into this clone. It removes the `with` line only when it is exactly the line that `--with` wrote, with the absolute path of this clone. It keeps any other `with` line and names it. Remove the folder from such a line by hand. Factories that exist keep their settings.

### Take the defaults from factories that exist

Do these steps in order.

1. Run `./install.sh --without`, as above. `lfy` adds `defaults/` to a factory again each time it starts, restarts or registers the factory.
2. Delete the line with the clone's `defaults/` from each `~/.sfy/factories/*/bases`.
3. Restart each factory by its name:

   ```sh
   SFY_HOME=~/.sfy/factories/<name> sfy restart
   ```

   Do not use `lfy restart`. Plain `sfy restart` in a working folder can pick another factory.

A factory keeps its name. Keep the clone until no `bases` file lists it, because sfy fails to load a factory that lists a missing folder.

## License

MIT. See [LICENSE](LICENSE).
