#!/bin/sh
# Set up a machine for sfy workers and reviewers. Safe to run twice.
# Usage: machine/install.sh [--check] [--multiplexer rex|tmux] [--no-tools]
#                           [--no-skills] [--skills-repo DIR] [--clone-skills]
#                           [--no-slice] [home]
#   --check            install nothing, list what the machine lacks with the
#                      fix for each item, and exit 1 when anything is missing.
#                      On macOS it skips the Linux sandbox items.
#   --multiplexer NAME with --check, test for this terminal tool: rex (the
#                      default) or tmux
#   --no-tools         skip the go install step and the uv install
#   --no-skills        skip linking the skills
#   --skills-repo DIR  agent-workflow checkout to link skills from. The env
#                      var SKILLS_REPO sets it too. The default is
#                      <home>/.local/share/agent-workflow
#   --clone-skills     clone agent-workflow into the skills folder when it is
#                      missing. Without it, the script prints the clone
#                      command and skips the skills
#   --no-slice         skip running agents in sfy-agents.slice and the CPU
#                      weight drop-in for rex.service. With --check, skip
#                      their rows
#   home              home folder to install into, defaults to $HOME
set -eu

# One Go tool per line, as module@version. Change a version here to upgrade.
# An overlay that wants other tools runs machine/install.sh --no-tools and installs its own.
# mermaid-ascii has no v-prefixed tags, so it pins the commit of tag 1.6.1.
TOOLS="
github.com/JacobJNilsson/anti-slop-go/cmd/antislop@v1.4.1
github.com/JacobJNilsson/godebt/cmd/godebt@v0.4.0
mvdan.cc/gofumpt@v0.10.0
golang.org/x/tools/cmd/goimports@v0.44.0
github.com/segmentio/golines@v0.13.0
golang.org/x/tools/gopls@v0.21.1
honnef.co/go/tools/cmd/staticcheck@v0.7.0
github.com/AlexanderGrooff/mermaid-ascii@5f00e3d9ac9f
github.com/caveman-ai/trim-1/cmd/trim@v0.1.0
github.com/charmbracelet/glow/v2@v2.1.1
github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.10.1
"

# The uv version to install from the astral-sh/uv GitHub release.
UV_VERSION=0.13.10

skills_url=https://github.com/JacobJNilsson/agent-workflow.git
tools=1
skills=1
slice=1
clone=0
check=0
mux=rex
home=${HOME:-}
skills_repo=${SKILLS_REPO:-}
while [ $# -gt 0 ]; do
	case $1 in
	--check) check=1 ;;
	--multiplexer)
		case ${2:-} in
		rex | tmux) mux=$2 ;;
		*)
			echo "error: --multiplexer needs rex or tmux" >&2
			exit 2
			;;
		esac
		shift
		;;
	--no-tools) tools=0 ;;
	--no-skills) skills=0 ;;
	--no-slice) slice=0 ;;
	--clone-skills) clone=1 ;;
	--skills-repo)
		if [ $# -lt 2 ]; then
			echo "error: --skills-repo needs a folder" >&2
			exit 2
		fi
		skills_repo=$2
		shift
		;;
	-*)
		echo "error: unknown flag $1" >&2
		exit 2
		;;
	*) home=$1 ;;
	esac
	shift
done
if [ -z "$home" ]; then
	echo "error: no home folder" >&2
	exit 2
fi
[ -n "$skills_repo" ] || skills_repo=$home/.local/share/agent-workflow
rex_dropin=$home/.config/systemd/user/rex.service.d/50-lagom.conf
rex_dir=$home/.config/rex
# The install owns the lines between these markers in init.lua and replaces
# only them on a later run.
rex_begin='-- BEGIN lagom-factory: machine/install.sh writes this block'
rex_end='-- END lagom-factory'

here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
. "$repo/lib/link.sh"

# machine_os prints the system name. The test hook CHECK_OS overrides it.
machine_os() {
	printf '%s\n' "${CHECK_OS:-$(uname -s 2>/dev/null || true)}"
}

# user_systemctl ARG... runs systemctl --user. The sfy process and a fresh
# login may lack XDG_RUNTIME_DIR, which systemctl needs to find the user bus.
user_systemctl() (
	XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
	export XDG_RUNTIME_DIR
	systemctl --user "$@"
)

# load_state UNIT prints the unit's LoadState, which is "loaded" when the user
# manager has read its file.
load_state() {
	user_systemctl show -p LoadState --value "$1" 2>/dev/null
}

# probe CMD [ARG...] runs CMD in a subshell with the probe PATH (CHECK_PATH,
# else PATH) and HOME set to the home argument. It returns the status of CMD.
# Every command that inspects the machine goes through probe, and nothing
# else does. A test sets CHECK_PATH to a folder of fakes, and a command that
# skips probe would run the real tool.
probe() (
	PATH=${CHECK_PATH:-$PATH}
	HOME=$home
	export PATH HOME
	"$@"
)

# tool_bin MODULE@VERSION prints the binary name that go install gives: the
# last path element, or the one before it when the last is a major version.
tool_bin() {
	mod=${1%@*}
	name=${mod##*/}
	case $name in
	v[0-9]*)
		case ${name#v} in
		*[!0-9]*) ;;
		*)
			mod=${mod%/*}
			name=${mod##*/}
			;;
		esac
		;;
	esac
	printf '%s\n' "$name"
}

# go_bin_dir prints the folder that go install writes to for the home. It
# fails when go is missing.
go_bin_dir() {
	dir=$(probe go env GOBIN) || return 1
	if [ -z "$dir" ]; then
		dir=$(probe go env GOPATH) || return 1
		dir=$dir/bin
	fi
	printf '%s\n' "$dir"
}

install_tools() {
	if ! command -v go >/dev/null 2>&1; then
		echo "error: go is not installed" >&2
		exit 1
	fi
	for tool in $TOOLS; do
		echo "go install $tool"
		HOME="$home" go install "$tool"
	done
	gobin=$(go_bin_dir)
	case ":$PATH:" in
	*":$gobin:"*) ;;
	*) echo "note: add $gobin to PATH so agents find the tools" ;;
	esac
}

# uv_ok succeeds when <home>/.local/bin/uv prints the pinned version.
uv_ok() {
	[ "$(probe "$home/.local/bin/uv" --version 2>/dev/null || true)" = "uv $UV_VERSION" ]
}

# uv_target prints the release target triple for this machine. It fails for
# an unsupported OS or CPU.
uv_target() {
	os=$(uname -s 2>/dev/null || true)
	cpu=$(uname -m 2>/dev/null || true)
	case $cpu in
	x86_64 | amd64) cpu=x86_64 ;;
	aarch64 | arm64) cpu=aarch64 ;;
	*) return 1 ;;
	esac
	case $os in
	Darwin) printf '%s-apple-darwin\n' "$cpu" ;;
	Linux) printf '%s-unknown-linux-gnu\n' "$cpu" ;;
	*) return 1 ;;
	esac
}

# verify_sum SUMFILE checks the archive named in SUMFILE in the current folder.
verify_sum() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum -c "$1" >/dev/null 2>&1
	else
		shasum -a 256 -c "$1" >/dev/null 2>&1
	fi
}

# install_uv downloads the pinned uv release, checks its sha256 and installs
# uv and uvx into <home>/.local/bin. It does nothing when the pinned version
# is already there.
install_uv() {
	if uv_ok; then
		echo "uv $UV_VERSION is already installed"
		return
	fi
	command -v curl >/dev/null 2>&1 || {
		echo "error: curl is not installed" >&2
		exit 1
	}
	target=$(uv_target) || {
		echo "error: no uv release for this OS and CPU" >&2
		exit 1
	}
	name=uv-$target
	url=https://github.com/astral-sh/uv/releases/download/$UV_VERSION/$name.tar.gz
	work=$(mktemp -d)
	echo "install uv $UV_VERSION from $url"
	if ! (
		cd "$work"
		# set -e is off inside an if condition, so each step checks itself.
		curl -fsSL -o "$name.tar.gz" "$url" || {
			echo "error: could not download $url" >&2
			exit 1
		}
		curl -fsSL -o "$name.tar.gz.sha256" "$url.sha256" || {
			echo "error: could not download $url.sha256" >&2
			exit 1
		}
		verify_sum "$name.tar.gz.sha256" || {
			echo "error: the sha256 of $name.tar.gz does not match $name.tar.gz.sha256" >&2
			exit 1
		}
		tar -xzf "$name.tar.gz" || exit 1
		mkdir -p "$home/.local/bin" || exit 1
		install -m 755 "$name/uv" "$home/.local/bin/uv" || exit 1
		install -m 755 "$name/uvx" "$home/.local/bin/uvx" || exit 1
	); then
		rm -rf "$work"
		exit 1
	fi
	rm -rf "$work"
}

install_skills() {
	if [ ! -d "$skills_repo/skills" ]; then
		if [ "$clone" = 1 ]; then
			command -v git >/dev/null 2>&1 || {
				echo "error: git is not installed" >&2
				exit 1
			}
			mkdir -p "$(dirname "$skills_repo")"
			git clone "$skills_url" "$skills_repo"
		else
			echo "skipped: no agent-workflow checkout at $skills_repo, so no skills are linked"
			echo "  clone it: git clone $skills_url $skills_repo"
			echo "  then run this script again, or pass --clone-skills"
			return
		fi
	fi
	for dir in "$skills_repo"/skills/*/; do
		[ -d "$dir" ] || continue
		name=$(basename "$dir")
		# A link into the old machine/skills folder is stale, so replace it.
		link "${dir%/}" "$home/.claude/skills/$name" machine/skills
	done
	if [ -f "$skills_repo/skills/why/git-why" ]; then
		link "$skills_repo/skills/why/git-why" "$home/.local/bin/git-why" machine/skills
	fi
}

# unit_skip_reason prints why the install takes no systemd user units for this
# home, and succeeds. It prints nothing and fails when the home can take units.
# The user manager reads units only from $HOME, so another home takes none.
unit_skip_reason() {
	os=$(machine_os)
	if [ "$os" != Linux ]; then
		echo "this is $os, not Linux"
	elif ! command -v systemctl >/dev/null 2>&1; then
		echo "systemctl is not on PATH"
	elif [ "$home" != "${HOME:-}" ]; then
		echo "the user manager reads units only from \$HOME, not $home"
	else
		return 1
	fi
}

# install_slice makes sfy run every agent and Check in sfy-agents.slice. It
# links machine/agents.toml, which turns agent_prefix on, last and only after
# each probe passes. It skips a home that unit_skip_reason rejects.
install_slice() {
	if reason=$(unit_skip_reason); then
		echo "skipped: agents run in no slice, because $reason"
		return 0
	fi
	slice_fail() {
		echo "error: agents do not run in the slice: $1" >&2
		exit 1
	}
	units=$home/.config/systemd/user
	link "$repo/bin/sfy-slice" "$home/.local/bin/sfy-slice" || slice_fail "cannot link sfy-slice"
	for unit in sfy.slice sfy-agents.slice; do
		link "$repo/machine/systemd/$unit" "$units/$unit" || slice_fail "cannot link $unit"
	done

	user_systemctl daemon-reload || slice_fail "systemctl --user daemon-reload failed"
	for unit in sfy.slice sfy-agents.slice; do
		state=$(load_state "$unit") || true
		[ "$state" = loaded ] || slice_fail "$unit has LoadState '$state', not loaded"
	done

	out=$("$home/.local/bin/sfy-slice" cat /proc/self/cgroup 2>&1) || slice_fail "sfy-slice failed: $out"
	case $out in
	*/sfy.slice/sfy-agents.slice/*) ;;
	*) slice_fail "sfy-slice ran a command outside sfy-agents.slice. It needs systemd 254 or newer. Its cgroup: $out" ;;
	esac

	# sfy config reads only config files. A temporary home keeps the real
	# factories' settings out of the test.
	tmphome=$(mktemp -d) || slice_fail "cannot make a temporary home"
	trap 'rm -rf "$tmphome"' EXIT
	mkdir "$tmphome/.sfy"
	cp "$repo/machine/agents.toml" "$tmphome/.sfy/config.toml"
	st=0
	out=$(cd "$tmphome" && env -u SFY_NAME_PREFIX HOME="$tmphome" SFY_HOME="$tmphome/.sfy" sfy config 2>&1) || st=$?
	rm -rf "$tmphome"
	trap - EXIT
	[ "$st" = 0 ] || slice_fail "sfy config refused agent_prefix, so upgrade sfy to v0.12.0 or newer: $out"

	link "$repo/machine/agents.toml" "$home/.sfy/config.d/60-lagom-agents.toml" || slice_fail "cannot link agents.toml"
	echo "note: restart each factory, so its agents start in sfy-agents.slice: lfy restart in a lagom factory, sfy restart in another"
}

# rex_dropin_applied succeeds when the user manager reads this home's drop-in
# for rex.service. DropInPaths lists the drop-in files, split by spaces.
rex_dropin_applied() {
	paths=$(user_systemctl show -p DropInPaths --value rex.service 2>/dev/null) || return 1
	case " $paths " in
	*" $rex_dropin "*) return 0 ;;
	esac
	return 1
}

# install_rex_weight links the drop-in that puts rex.service in app.slice with
# CPUWeight=200. It never runs rex and never starts, stops or restarts a unit,
# so a running Rex server keeps its place until the operator moves it. It skips
# a home that unit_skip_reason rejects.
install_rex_weight() {
	if reason=$(unit_skip_reason); then
		echo "skipped: the Rex service gets no CPU weight, because $reason"
		return 0
	fi
	rex_fail() {
		echo "error: the Rex weight does not apply: $1" >&2
		exit 1
	}
	link "$repo/machine/systemd/rex.service.d/50-lagom.conf" "$rex_dropin" || rex_fail "cannot link the drop-in"
	user_systemctl daemon-reload || rex_fail "systemctl --user daemon-reload failed"
	state=$(load_state rex.service) || true
	if [ "$state" != loaded ]; then
		echo "note: rex.service is not loaded, so the Rex weight applies after rex server install"
		return 0
	fi
	rex_dropin_applied || rex_fail "rex.service does not list $rex_dropin in DropInPaths"
}

# rex_bin prints the Rex CLI that bin/sfy-rex finds, and fails when there is
# none.
rex_bin() {
	probe /bin/sh "$here/../bin/sfy-rex" which 2>/dev/null
}

# rex_resume_rules REX succeeds when the Rex CLI REX loads
# machine/rex/lagom.lua.
# A Rex without resume rules has no rex.set and rejects the file. Such a Rex
# cannot resume Claude either.
rex_resume_rules() {
	probe "$1" config check "$here/rex/lagom.lua" >/dev/null 2>&1
}

# write_rex_block makes init.lua in $rex_dir require machine/rex/lagom.lua.
# It replaces an existing marked block in place and appends a missing one. It
# keeps every line outside the block except blank lines at the end of the
# file, and it writes through a symlink. It fails when init.lua holds the
# begin marker without the end marker.
write_rex_block() {
	file=$rex_dir/init.lua
	block="$rex_begin
require(\"lagom\")
$rex_end"
	old=
	[ ! -e "$file" ] || old=$(cat "$file")
	if printf '%s\n' "$old" | grep -qxF -e "$rex_begin"; then
		printf '%s\n' "$old" | grep -qxF -e "$rex_end" || return 1
		new=$(printf '%s\n' "$old" | awk -v b="$rex_begin" -v e="$rex_end" -v blk="$block" '
			$0 == b { print blk; skip = 1; next }
			skip && $0 == e { skip = 0; next }
			!skip')
	elif [ -n "$old" ]; then
		new=$(printf '%s\n\n%s\n' "$old" "$block")
	else
		new=$block
	fi
	if [ -e "$file" ] && [ "$new" = "$old" ]; then
		echo "ok: $file already requires lagom"
		return 0
	fi
	mkdir -p "$rex_dir"
	if ! printf '%s\n' "$new" >"$file"; then
		echo "error: cannot write $file" >&2
		exit 1
	fi
	echo "updated: $file requires lagom"
}

# install_rex_resume turns off Rex's Claude resume rule. It links
# machine/rex/lagom.lua into $rex_dir and adds the marked block to init.lua.
# It skips both when no Rex is found or when this Rex has no resume rules, so
# init.lua never holds a line that this Rex cannot load.
install_rex_resume() {
	if ! rex=$(rex_bin); then
		echo "skipped: Rex keeps its Claude resume rule, because rex is not on PATH"
		return 0
	fi
	if ! rex_resume_rules "$rex"; then
		echo "note: this Rex has no resume rules, so it cannot resume Claude, and init.lua stays as it is"
		return 0
	fi
	link "$here/rex/lagom.lua" "$rex_dir/lagom.lua"
	if ! write_rex_block; then
		echo "error: $rex_dir/init.lua has the line '$rex_begin' but no '$rex_end'" >&2
		exit 1
	fi
}

# The probes. Each succeeds when its requirement holds. All of them go
# through probe.

# on_path NAME succeeds when NAME is on the probe PATH.
on_path() {
	probe command -v "$1" >/dev/null 2>&1
}

# rex_found succeeds when bin/sfy-rex finds a Rex CLI. It uses the copy in
# this repo, so it works before install.sh links the script.
rex_found() {
	probe /bin/sh "$here/../bin/sfy-rex" which >/dev/null 2>&1
}

# apparmor_ok succeeds unless AppArmor blocks user namespaces and no bwrap
# profile exists.
apparmor_ok() {
	restrict=$(probe sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || true)
	[ "$restrict" != 1 ] || [ -f "${APPARMOR_DIR:-/etc/apparmor.d}/bwrap" ]
}

# bwrap_ok succeeds when bwrap is missing (another row reports that) or runs.
bwrap_ok() {
	on_path bwrap || return 0
	probe bwrap --unshare-user --unshare-net --ro-bind / / true >/dev/null 2>&1
}

# git_identity succeeds when the home has a global git name and email.
git_identity() {
	name=$(probe git config --global user.name 2>/dev/null || true)
	email=$(probe git config --global user.email 2>/dev/null || true)
	[ -n "$name" ] && [ -n "$email" ]
}

# gh_workflow succeeds when gh is missing (another row reports that) or its
# token has the workflow scope.
gh_workflow() {
	on_path gh || return 0
	out=$(probe gh auth status 2>&1 || true)
	case $out in
	*workflow*) return 0 ;;
	esac
	return 1
}

# slice_ok succeeds when systemctl is missing, or when agents run in
# sfy-agents.slice: the config link and the script exist and both units load.
slice_ok() {
	on_path systemctl || return 0
	[ -e "$home/.sfy/config.d/60-lagom-agents.toml" ] && [ -x "$home/.local/bin/sfy-slice" ] || return 1
	[ "$(probe load_state sfy.slice)" = loaded ] && [ "$(probe load_state sfy-agents.slice)" = loaded ]
}

# rex_weight_ok succeeds when systemctl is missing, when rex.service is not
# loaded, or when rex.service reads this home's drop-in.
rex_weight_ok() {
	on_path systemctl || return 0
	[ "$(probe load_state rex.service)" = loaded ] || return 0
	probe rex_dropin_applied
}

# rex_resume_off succeeds when no Rex is found (another row reports that),
# when this Rex has no resume rules, or when rex config check lists the
# Claude rule as removed. It prints a note for a Rex without resume rules.
rex_resume_off() {
	rex=$(rex_bin) || return 0
	if ! rex_resume_rules "$rex"; then
		echo "note: this Rex has no resume rules, so it cannot resume Claude"
		return 0
	fi
	out=$(probe "$rex" config check "$rex_dir/init.lua" 2>&1) || return 1
	case $out in
	*"claude removed"*) return 0 ;;
	esac
	return 1
}

# requirements prints the table that run_check reads, one row per line:
#   probe|message|linux fix|darwin fix
# An empty fix means that OS does not need the row. No field may contain "|".
# The probe field is a function name and at most one argument without spaces.
# It reads $home, $here, $gobin and $mux.
requirements() {
	apt_sandbox="sudo apt install bubblewrap socat"
	printf '%s|%s|%s|%s\n' "on_path bwrap" "bwrap is not on PATH" "$apt_sandbox" ""
	printf '%s|%s|%s|%s\n' "on_path socat" "socat is not on PATH" "$apt_sandbox" ""
	if [ "$mux" = tmux ]; then
		printf '%s|%s|%s|%s\n' "on_path tmux" "tmux is not on PATH" "sudo apt install tmux" "brew install tmux"
	else
		printf '%s|%s|%s|%s\n' "rex_found" "rex is not on PATH" \
			"install Rex, then link its CLI to /usr/local/bin/rex, or run this check with --multiplexer tmux" \
			"install the Rex app, which bin/sfy-rex finds in its app bundle, or run this check with --multiplexer tmux"
		printf '%s|%s|%s|%s\n' "rex_resume_off" "Rex can resume Claude sessions on its own" \
			"machine/install.sh" "machine/install.sh"
	fi
	printf '%s|%s|%s|%s\n' "on_path claude" "claude is not on PATH" \
		"install Claude Code, then: sudo ln -s $home/.local/bin/claude /usr/local/bin/claude" \
		"install Claude Code, then put $home/.local/bin on PATH"
	printf '%s|%s|%s|%s\n' "on_path go" "go is not on PATH" \
		"install Go to /usr/local/go and add /usr/local/go/bin to PATH" "brew install go"
	printf '%s|%s|%s|%s\n' "on_path git" "git is not on PATH" "sudo apt install git" "brew install git"
	printf '%s|%s|%s|%s\n' "on_path gh" "gh is not on PATH" "sudo apt install gh" "brew install gh"
	for tool in $TOOLS; do
		bin=$(tool_bin "$tool")
		fix="machine/install.sh (go install $tool into $gobin), and put $gobin on PATH"
		printf '%s|%s|%s|%s\n' "on_path $bin" "$bin is not on PATH" "$fix" "$fix"
	done
	fix="machine/install.sh (installs uv $UV_VERSION into $home/.local/bin)"
	printf '%s|%s|%s|%s\n' "uv_ok" "uv $UV_VERSION is not installed in $home/.local/bin" "$fix" "$fix"
	printf '%s|%s|%s|%s\n' "apparmor_ok" "AppArmor blocks user namespaces and no bwrap profile exists" \
		"sudo cp $here/apparmor/bwrap /etc/apparmor.d/bwrap && sudo apparmor_parser -r /etc/apparmor.d/bwrap" ""
	printf '%s|%s|%s|%s\n' "bwrap_ok" "the bwrap probe failed" \
		'see "Allow bwrap to create user namespaces" in docs/new-machine.md' ""
	fix="git config --global user.name NAME && git config --global user.email ID+LOGIN@users.noreply.github.com"
	printf '%s|%s|%s|%s\n' "git_identity" "no global git identity" "$fix" "$fix"
	fix="gh auth refresh -h github.com -s workflow"
	printf '%s|%s|%s|%s\n' "gh_workflow" "the gh token lacks the workflow scope" "$fix" "$fix"
	if [ "$slice" = 1 ]; then
		printf '%s|%s|%s|%s\n' "slice_ok" "agents do not run in sfy-agents.slice" \
			"machine/install.sh, and upgrade sfy first if it refuses agent_prefix" ""
		printf '%s|%s|%s|%s\n' "rex_weight_ok" "rex.service lacks the CPU weight drop-in" "machine/install.sh" ""
	fi
}

# run_check reports each missing item with its fix. Exits 1 when any is missing.
# Test hooks:
#   CHECK_OS      overrides uname -s.
#   APPARMOR_DIR  overrides /etc/apparmor.d.
#   CHECK_PATH    is the PATH that the probes search and run with. It defaults
#                 to PATH. The script itself always runs on PATH.
run_check() {
	missing=0
	miss() {
		echo "MISSING: $1"
		echo "  fix: $2"
		missing=1
	}
	os=$(machine_os)
	gobin=$(go_bin_dir 2>/dev/null) || gobin=$home/go/bin
	# The loop reads a here-document and not a pipe, so it keeps $missing.
	while IFS='|' read -r probe_cmd message linux_fix darwin_fix; do
		if [ "$os" = Darwin ]; then
			fix=$darwin_fix
		else
			fix=$linux_fix
		fi
		[ -n "$fix" ] || continue
		$probe_cmd || miss "$message" "$fix"
	done <<EOF
$(requirements)
EOF
	if [ "$missing" = 0 ]; then
		echo "ok: nothing is missing"
	fi
	exit "$missing"
}

if [ "$check" = 1 ]; then
	run_check
fi
if [ "$tools" = 1 ]; then
	install_tools
	install_uv
fi
if [ "$skills" = 1 ]; then
	install_skills
fi
if [ "$slice" = 1 ]; then
	install_slice
	install_rex_weight
fi
install_rex_resume
