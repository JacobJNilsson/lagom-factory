# New machine

This checklist sets up a fresh machine for sfy and lagom-factory. Pick your system, then work through its list in order. The [README](../README.md#getting-started) shows the short path. Run `machine/install.sh --check` at any point. It lists each missing item with its fix and exits 1 when something is missing. Every command runs from the clone of lagom-factory, unless the step says otherwise.

Both lists share the later steps: a git identity, a GitHub login, `sfy hooks install`, and `machine/install.sh`. Use `--multiplexer tmux` with `--check` if you use tmux and not Rex.

## Linux

The steps use `apt`, tested on Ubuntu 24.04 (arm64). On another distribution, install the same packages with your package manager.

An Oracle VPS with Ubuntu 24.04 (arm64) can run this whole list with one command, `laptop/new-machine.sh` in [lagom-vps](https://github.com/JacobJNilsson/lagom-vps), which you run from your Mac. It also links the VPS to your sfy-web server and starts the first factory. Pass `--github` to include the GitHub login. [One command for a new machine](https://github.com/JacobJNilsson/lagom-vps/blob/main/docs/07-new-machine.md) says what you need first.

1. Install the sandbox packages and git. Without bubblewrap and socat, Claude's sandbox cannot start and every worker exits at once. Install `gh` from [cli.github.com](https://github.com/cli/cli/blob/trunk/docs/install_linux.md) if your repository has no package. `less` 581 or newer is optional, for clickable links in the notes pane.

   ```sh
   sudo apt install bubblewrap socat git gh jq
   ```

2. Install [Claude Code](https://docs.claude.com/en/docs/claude-code/overview), which puts `claude` in `~/.local/bin`, then run `claude` once to log in.

3. Install a terminal tool. Use tmux.

   - tmux: `sudo apt install tmux`. Then follow [No Rex? Use tmux](../README.md#no-rex-use-tmux) in the README.
   - Rex: only if you already have it. Link its CLI to `/usr/local/bin/rex`.

4. Install sfy 0.39.0 or newer. Download the amd64 or arm64 tarball from the [simple-factory releases](https://github.com/JacobJNilsson/simple-factory/releases) and put `sfy` in `~/.local/bin`. Link it once with sudo. Later updates with `sfy restart --update` replace the binary and need no sudo.

   ```sh
   sudo ln -s ~/.local/bin/sfy /usr/local/bin/sfy
   ```

   Homebrew also runs on Linux. The tap's `sfy` cask lists Linux tarballs for arm64 and amd64, so `brew install jacobjnilsson/tap/sfy` may work if your Homebrew installs casks on Linux. This repo did not test that route. The tarball is the tested one.

5. Clone lagom-factory. Keep the folder, because your factories and the installed commands read it. Run every later command of this list from that folder.

   ```sh
   git clone https://github.com/JacobJNilsson/lagom-factory.git ~/lagom-factory
   cd ~/lagom-factory
   ```

6. Make `~/.sfy` writable only by you, add the line `with = ["~/lagom-factory/defaults"]` to `~/.sfy/config.toml`, and make `defaults/` writable only by you. [Step 4 of the README](../README.md#install-steps) gives the commands and says where the line goes.

7. Allow bwrap to create user namespaces. Ubuntu 24.04 and later block this for unprivileged programs. Install the AppArmor profile from this repo and load it. Skip this step on a system without AppArmor.

   ```sh
   sudo cp machine/apparmor/bwrap /etc/apparmor.d/bwrap
   sudo apparmor_parser -r /etc/apparmor.d/bwrap
   bwrap --unshare-user --unshare-net --ro-bind / / true
   ```

   The last command prints nothing when the sandbox works.

8. Put `~/.local/bin` on the `PATH` of your login shell. sfy reads that `PATH` each time the sfy process starts.

9. Set a global git identity, or workers cannot commit. Use your own name and the address that you commit with. A GitHub noreply address keeps the real address private.

   ```sh
   git config --global user.name "Your Name"
   git config --global user.email "ID+LOGIN@users.noreply.github.com"
   ```

10. Log in to GitHub, and give the token the `workflow` scope so workers can push CI files. At `gh auth login`, pick HTTPS as the git protocol. The factory pushes over HTTPS with the `gh` login. The sandbox hides that login from agents, and it hides `~/.ssh`, so an SSH key does not work there either. Then run `gh auth setup-git`, so git uses the `gh` token. Use `https://github.com/...` URLs for the repos you give the factory.

   ```sh
   gh auth login
   gh auth setup-git
   gh auth refresh -h github.com -s workflow
   ```

11. Run `sfy hooks install` once, from a terminal outside any agent session. It adds sfy's hooks to your Claude Code settings. `sfy register` needs them. See [Register a running agent](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md#register-a-running-agent) in the sfy docs.

    ```sh
    sfy hooks install
    ```

12. Run the machine setup and link the scripts. If your GitHub login can read the private repo [agent-workflow](https://github.com/JacobJNilsson/agent-workflow), add `--clone-skills` to get its skills, including `git-why`. Without the skills, ignore the `skipped:` lines about them. Add `--slice` to also put every agent in a low-priority CPU slice and give `rex.service` more CPU weight. That needs systemd 254 or newer and a user bus, so run `loginctl enable-linger` first. [Run agents in a low-priority slice](../README.md#run-agents-in-a-low-priority-slice) in the README lists the steps and the undo steps. The script also turns off Rex's Claude resume rule in `~/.config/rex/init.lua`, as [Keep Rex from resuming Claude](../README.md#keep-rex-from-resuming-claude) describes.

    ```sh
    machine/install.sh
    ./install.sh
    ```

    With Rex, run `./install.sh --rex` instead of `./install.sh`.

    `./install.sh` links the lagom scripts into `~/.local/bin`. If you passed `--slice`, restart each running factory so its agents start in the slice. To update lagom later, run `git pull` in the clone, then `sfy restart` in each lagom factory. `sfy restart --update` updates sfy only.

13. Test the setup. Check the whole list, then test the sandbox in a worker folder.

    ```sh
    machine/install.sh --check
    claude -p --settings ~/.sfy/factories/<name>/sessions/worker-<id>/settings.json "hi"
    ```

    The second command needs a worker session, so run it after your first factory has started a worker. `ls ~/.sfy/factories` shows the factory names.

Then start a factory with `sfy up` in its folder, as in the [README](../README.md#start-your-first-factory).

## macOS

1. Install [Homebrew](https://brew.sh), then the tools. Homebrew puts them on the `PATH`.

   ```sh
   brew install git gh jq tmux
   ```

   The sandbox uses Seatbelt, so you need neither bubblewrap, socat nor the AppArmor profile. `machine/install.sh --check` skips them on macOS.

2. Install [Claude Code](https://docs.claude.com/en/docs/claude-code/overview), then run `claude` once to log in.

3. Install a terminal tool. Use tmux and follow [No Rex? Use tmux](../README.md#no-rex-use-tmux). Rex: only if you already have it. `bin/sfy-rex` finds its CLI inside the app bundle when `rex` is not on the `PATH`.

4. Install sfy 0.39.0 or newer.

   ```sh
   brew install jacobjnilsson/tap/sfy
   ```

5. Clone lagom-factory. Keep the folder, because your factories and the installed commands read it. Run every later command of this list from that folder.

   ```sh
   git clone https://github.com/JacobJNilsson/lagom-factory.git ~/lagom-factory
   cd ~/lagom-factory
   ```

6. Set up `~/.sfy` and the `with` line, as step 6 of the Linux list says.

7. Put `~/.local/bin` on the `PATH`, in your shell profile.

8. Run `sfy hooks install` once, from a terminal outside any agent session. It adds sfy's hooks to your Claude Code settings. `sfy register` needs them. See [Register a running agent](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md#register-a-running-agent) in the sfy docs.

   ```sh
   sfy hooks install
   ```

9. Set the git identity, log in to GitHub with the `workflow` scope, and run `machine/install.sh` and `./install.sh`, or `./install.sh --rex` with Rex. These are the git identity, GitHub login and install steps of the Linux list.

10. Run `machine/install.sh --check`, with `--multiplexer tmux` if you use tmux. Fix each item it lists.

11. Optional: connect this Mac to sfy-web, so that you can start and control its factories from the sfy-web page. Follow [Connect a Mac](https://github.com/JacobJNilsson/sfy-web#connect-a-mac) in the sfy-web README. Then hide the agent's key from the agents of this Mac. A Mac lead or worker that reads `~/.config/sfy-web/id_ed25519` could dial agent-vps as this Mac. Set `deny_read` in `~/.sfy/config.toml` to the built-in list plus `~/.config/sfy-web` and `~/.config/gh`:

    ```toml
    deny_read = ["<each path of the built-in list>", "~/.config/sfy-web", "~/.config/gh"]
    ```

    The built-in list is in the `deny_read` row of the [sfy configuration docs](https://github.com/JacobJNilsson/simple-factory/blob/main/docs/configuration.md). Write it out in full, because a list in a nearer layer replaces the built-in list instead of adding to it. Run `sfy config` and check that the `deny_read` line names `~/.config/sfy-web` and the built-in paths.

    The factories of a Mac run only while it is awake. When it sleeps, they stop, and the sfy-web page shows the Mac as "offline since" the time of its last heartbeat.

Then start a factory with `sfy up` in its folder, as in the [README](../README.md#start-your-first-factory). Update lagom with `git pull` in the clone and `sfy restart`.
