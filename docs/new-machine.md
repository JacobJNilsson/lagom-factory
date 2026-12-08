# New machine

This checklist sets up a fresh machine for sfy and lagom-factory. Pick your system, then work through its list in order. The [README](../README.md#getting-started) shows the short path. Run `machine/install.sh --check` at any point. It lists each missing item with its fix and exits 1 when something is missing. Every command runs from the clone of lagom-factory, unless the step says otherwise.

Both lists share the later steps: a git identity, a GitHub login, `sfy hooks install`, and `machine/install.sh`. Use `--multiplexer tmux` with `--check` if you use tmux and not Rex.

## Linux

The steps use `apt`, tested on Ubuntu 24.04 (arm64). On another distribution, install the same packages with your package manager.

1. Install the sandbox packages and git. Without bubblewrap and socat, Claude's sandbox cannot start and every worker exits at once. Install `gh` from [cli.github.com](https://github.com/cli/cli/blob/trunk/docs/install_linux.md) if your repository has no package. `less` 581 or newer is optional, for clickable links in the notes pane.

   ```sh
   sudo apt install bubblewrap socat git gh jq
   ```

2. Clone lagom-factory. Keep the folder, because the commands that the install links point into it. Run every later command of this list from that folder.

   ```sh
   git clone https://github.com/JacobJNilsson/lagom-factory.git ~/lagom-factory
   cd ~/lagom-factory
   ```

3. Allow bwrap to create user namespaces. Ubuntu 24.04 and later block this for unprivileged programs. Install the AppArmor profile from this repo and load it. Skip this step on a system without AppArmor.

   ```sh
   sudo cp machine/apparmor/bwrap /etc/apparmor.d/bwrap
   sudo apparmor_parser -r /etc/apparmor.d/bwrap
   bwrap --unshare-user --unshare-net --ro-bind / / true
   ```

   The last command prints nothing when the sandbox works.

4. Install Go 1.26 or newer from [go.dev](https://go.dev/dl/) into `/usr/local/go`. Install [Claude Code](https://docs.claude.com/en/docs/claude-code/overview), which puts `claude` in `~/.local/bin`, then run `claude` once to log in.

5. Install a terminal tool. Use tmux for the shortest path, or Rex if you have it.

   - tmux: `sudo apt install tmux`. Then follow [No Rex? Use tmux](../README.md#no-rex-use-tmux) in the README.
   - Rex: install the app and link its CLI to `/usr/local/bin/rex`.

6. Install sfy 0.19.0 or newer, which lfy needs. Download the amd64 or arm64 tarball from the [simple-factory releases](https://github.com/JacobJNilsson/simple-factory/releases) and put `sfy` in `~/.local/bin`. Link it once with sudo. Later updates with `sfy restart --update` replace the binary and need no sudo.

   ```sh
   sudo ln -s ~/.local/bin/sfy /usr/local/bin/sfy
   ```

   Homebrew also runs on Linux. The tap's `sfy` cask lists Linux tarballs for arm64 and amd64, so `brew install jacobjnilsson/tap/sfy` may work if your Homebrew installs casks on Linux. This repo did not test that route. The tarball is the tested one.

7. Put the tool folders `~/.local/bin`, `/usr/local/go/bin` and `~/go/bin` on the `PATH` of your login shell. sfy v0.15.0 or newer reads that `PATH` each time the sfy process starts.

8. Set a global git identity, or workers cannot commit. Use your own name and the address that you commit with. A GitHub noreply address keeps the real address private.

   ```sh
   git config --global user.name "Your Name"
   git config --global user.email "ID+LOGIN@users.noreply.github.com"
   ```

9. Log in to GitHub, and give the token the `workflow` scope so workers can push CI files. At `gh auth login`, pick HTTPS as the git protocol. Workers push from a sandbox that hides `~/.ssh`, so an SSH key does not work there. Then run `gh auth setup-git`, so git uses the `gh` token. Use `https://github.com/...` URLs for the repos you give the factory.

   ```sh
   gh auth login
   gh auth setup-git
   gh auth refresh -h github.com -s workflow
   ```

10. Run `sfy hooks install` once, from a terminal outside any agent session. It adds sfy's hooks to your Claude Code settings. `lfy register` needs them. See [Register a running agent](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md#register-a-running-agent) in the sfy docs.

    ```sh
    sfy hooks install
    ```

11. Install the Go tools and link the skills, including `git-why`. `--clone-skills` clones [agent-workflow](https://github.com/JacobJNilsson/agent-workflow) when it is missing. The tools include golangci-lint v2.10.1 and antislop v1.4.1, so workers can run `make check`. The script also puts every agent in a low-priority CPU slice. That step needs sfy v0.12.0 or newer, systemd 254 or newer, and a user bus, so run `loginctl enable-linger` first. It also links a drop-in that gives `rex.service` more CPU weight. Pass `--no-slice` to skip both. [Run agents in a low-priority slice](../README.md#run-agents-in-a-low-priority-slice) in the README lists the steps and the undo steps. The script also turns off Rex's Claude resume rule in `~/.config/rex/init.lua`, as [Keep Rex from resuming Claude](../README.md#keep-rex-from-resuming-claude) describes.

    ```sh
    machine/install.sh --clone-skills
    ./install.sh
    ```

    The Go tools serve Go repos. Without Go repos, run `machine/install.sh --clone-skills --no-tools`. Then `mdwatch` shows `notes.md` with `cat`, because `glow` is one of the tools.

    With Rex, run `./install.sh --rex` instead of `./install.sh`.

    `./install.sh` links `lfy` into `~/.local/bin`. After the install, restart each running factory so its agents start in the slice. To update lagom later, run `git pull` in the clone, then `lfy restart` in each lagom factory. `sfy restart --update` updates sfy only.

12. Test the setup. Check the whole list, then test the sandbox in a worker folder.

    ```sh
    machine/install.sh --check
    claude -p --settings ~/.sfy/factories/lfy-<name>/sessions/worker-<id>/settings.json "hi"
    ```

    The second command needs a worker session, so run it after your first factory has started a worker. `ls ~/.sfy/factories` shows the factory names.

Then start a factory with `lfy` in its folder, as in the [README](../README.md#start-your-first-factory).

## macOS

1. Install [Homebrew](https://brew.sh), then the tools. Homebrew puts them on the `PATH`.

   ```sh
   brew install git gh go jq tmux
   ```

   Leave out `tmux` if you use Rex. The sandbox uses Seatbelt, so you need neither bubblewrap, socat nor the AppArmor profile. `machine/install.sh --check` skips them on macOS.

2. Clone lagom-factory. Keep the folder, because the commands that the install links point into it. Run every later command of this list from that folder.

   ```sh
   git clone https://github.com/JacobJNilsson/lagom-factory.git ~/lagom-factory
   cd ~/lagom-factory
   ```

3. Install [Claude Code](https://docs.claude.com/en/docs/claude-code/overview), then run `claude` once to log in.

4. Install a terminal tool. With tmux, follow [No Rex? Use tmux](../README.md#no-rex-use-tmux). Rex runs as an app, and `bin/sfy-rex` finds its CLI inside the app bundle when `rex` is not on the `PATH`.

5. Install sfy 0.19.0 or newer, which lfy needs.

   ```sh
   brew install jacobjnilsson/tap/sfy
   ```

6. Put `~/go/bin` and `~/.local/bin` on the `PATH`, in your shell profile. Go tools land in `~/go/bin`, or in `GOBIN` when you set it.

7. Run `sfy hooks install` once, from a terminal outside any agent session. It adds sfy's hooks to your Claude Code settings. `lfy register` needs them. See [Register a running agent](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md#register-a-running-agent) in the sfy docs.

   ```sh
   sfy hooks install
   ```

8. Set the git identity, log in to GitHub with the `workflow` scope, and run `machine/install.sh --clone-skills` and `./install.sh`, or `./install.sh --rex` with Rex. These are the git identity, GitHub login and install steps of the Linux list.

9. Run `machine/install.sh --check`, with `--multiplexer tmux` if you use tmux. Fix each item it lists.

Then start a factory with `lfy` in its folder, as in the [README](../README.md#start-your-first-factory). Update lagom with `git pull` in the clone and `lfy restart`.
