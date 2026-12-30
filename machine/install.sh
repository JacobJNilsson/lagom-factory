#!/bin/sh
# Set up a machine for sfy workers and reviewers. Safe to run twice.
# Usage: machine/install.sh [--check] [--multiplexer rex|tmux] [--no-tools]
#                           [--no-skills] [--skills-repo DIR] [--clone-skills]
#                           [--slice] [--no-slice] [home]
#   --check            install nothing, list what the machine lacks with the
#                      fix for each item, and exit 1 when anything is missing.
#                      On macOS it skips the Linux sandbox items.
#   --multiplexer NAME with --check, test for this terminal tool: rex (the
#                      default) or tmux
#   --no-tools         does nothing. It stays so old commands still run
#   --no-skills        skip linking the skills
#   --skills-repo DIR  agent-workflow checkout to link skills from. The env
#                      var SKILLS_REPO sets it too. The default is
#                      <home>/.local/share/agent-workflow
#   --clone-skills     clone agent-workflow into the skills folder when it is
#                      missing. The repo is private: when git cannot clone
#                      it, the script links no skills and goes on. Without
#                      this flag, the script prints the clone command and
#                      skips the skills
#   --slice            run agents in sfy-agents.slice and add the CPU weight
#                      drop-in for rex.service. --check lists their rows only
#                      with this flag
#   --no-slice         does nothing. It stays so old commands still run
#   home              home folder to install into, defaults to $HOME
# probe and install_slice assign HOME and home inside subshells on purpose.
# shellcheck disable=SC2030,SC2031
set -eu

skills_url=https://github.com/JacobJNilsson/agent-workflow.git
skills=1
slice=0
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
	--no-tools) ;;
	--no-skills) skills=0 ;;
	--slice) slice=1 ;;
	--no-slice) ;;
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
. "$repo/lib/layout.sh"

# machine_os prints the system name. The test hook CHECK_OS overrides it.
machine_os() {
	printf '%s\n' "${CHECK_OS:-$(uname -s 2>/dev/null || true)}"
}

# user_systemctl ARG... runs systemctl --user. The sfy process and a fresh
# login may lack XDG_RUNTIME_DIR, which systemctl needs to find the user bus.
user_systemctl() (
	XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(probe id -u)}
	export XDG_RUNTIME_DIR
	probe systemctl --user "$@"
)

# load_state UNIT prints the unit's LoadState, which is "loaded" when the user
# manager has read its file.
load_state() {
	user_systemctl show -p LoadState --value "$1" 2>/dev/null
}

# probe CMD [ARG...] runs CMD in a subshell with the probe PATH (CHECK_PATH,
# else PATH) and HOME set to the home argument. It returns the status of CMD.
# Every command that inspects or changes the user manager, sfy or Rex goes
# through probe, and nothing else does. A test sets CHECK_PATH to a folder of
# fakes, and a command that skips probe would run the real tool.
probe() (
	PATH=${CHECK_PATH:-$PATH}
	HOME=$home
	export PATH HOME
	"$@"
)

# tool_notes prints one note for each optional tool that the probe PATH lacks.
# It never sets missing, so a machine without the tool still passes the check.
tool_notes() {
	on_path glow && return 0
	if [ "$os" = Darwin ]; then
		echo "note: glow is not on PATH, so mdwatch shows files with cat. Install it with brew install glow"
	else
		echo "note: glow is not on PATH, so mdwatch shows files with cat. Get it from https://github.com/charmbracelet/glow/releases"
	fi
}

install_skills() {
	if [ ! -d "$skills_repo/skills" ]; then
		if [ "$clone" = 1 ]; then
			command -v git >/dev/null 2>&1 || {
				echo "error: git is not installed" >&2
				exit 1
			}
			mkdir -p "$(dirname "$skills_repo")"
			if ! GIT_TERMINAL_PROMPT=0 git clone "$skills_url" "$skills_repo"; then
				echo "skipped: git could not clone $skills_url, so no skills are linked"
				echo "  after a GitHub login that can read the repo, run this script again with --clone-skills"
				echo "  or pass --skills-repo DIR for a checkout elsewhere"
				echo "  or pass --no-skills"
				return 0
			fi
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
	elif ! on_path systemctl; then
		echo "systemctl is not on PATH"
	elif [ "$home" != "${HOME:-}" ]; then
		echo "the user manager reads units only from \$HOME, not $home"
	else
		return 1
	fi
}

# slice_problem prints why agents cannot run in sfy-agents.slice and succeeds.
# It prints nothing and fails when they can: both units load, sfy-slice runs a
# command in the slice, and sfy accepts agent_prefix. Call it in a command
# substitution, so its trap removes the temporary home when the subshell ends.
slice_problem() {
	for unit in sfy.slice sfy-agents.slice; do
		state=$(load_state "$unit") || true
		if [ "$state" != loaded ]; then
			echo "$unit has LoadState '$state', not loaded"
			return 0
		fi
	done

	if ! out=$(probe "$home/.local/bin/sfy-slice" cat /proc/self/cgroup 2>&1); then
		echo "sfy-slice failed: $out"
		return 0
	fi
	case $out in
	*/sfy.slice/sfy-agents.slice/*) ;;
	*)
		echo "sfy-slice ran a command outside sfy-agents.slice. It needs systemd 254 or newer. Its cgroup: $out"
		return 0
		;;
	esac

	# sfy config reads only config files. A temporary home keeps the real
	# factories' settings out of the test.
	if ! tmphome=$(mktemp -d); then
		echo "cannot make a temporary home"
		return 0
	fi
	trap 'rm -rf "$tmphome"' EXIT
	mkdir "$tmphome/.sfy"
	cp "$repo/machine/agents.toml" "$tmphome/.sfy/config.toml"
	st=0
	out=$(
		cd "$tmphome"
		unset SFY_NAME_PREFIX
		SFY_HOME=$tmphome/.sfy
		export SFY_HOME
		home=$tmphome
		probe sfy config 2>&1
	) || st=$?
	if [ "$st" != 0 ]; then
		echo "sfy config refused agent_prefix, so upgrade sfy to v0.12.0 or newer: $out"
		return 0
	fi
	return 1
}

# install_slice makes sfy run every agent and Check in sfy-agents.slice. It
# links machine/agents.toml, which turns agent_prefix on, last and only after
# slice_problem finds nothing. It skips a home that unit_skip_reason rejects.
install_slice() {
	if reason=$(unit_skip_reason); then
		echo "skipped: agents run in no slice, because $reason"
		return 0
	fi
	slice_fail() {
		echo "error: agents do not run in the slice: $1" >&2
		exit 1
	}
	link_group "$repo" "$home" slice || slice_fail "cannot link sfy-slice and the units"

	user_systemctl daemon-reload || slice_fail "systemctl --user daemon-reload failed"
	if problem=$(slice_problem); then
		slice_fail "$problem"
	fi

	link_group "$repo" "$home" slice-config || slice_fail "cannot link agents.toml"
	echo "note: restart each factory, so its agents start in sfy-agents.slice: sfy restart"
}

# slice_ok succeeds when systemctl is missing, or when the slice and config
# links exist and slice_problem finds nothing.
slice_ok() {
	on_path systemctl || return 0
	group_installed "$home" slice || return 1
	group_installed "$home" slice-config || return 1
	if problem=$(slice_problem); then
		return 1
	fi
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
	link_group "$repo" "$home" rex-weight || rex_fail "cannot link the drop-in"
	user_systemctl daemon-reload || rex_fail "systemctl --user daemon-reload failed"
	state=$(load_state rex.service) || true
	if [ "$state" != loaded ]; then
		echo "note: rex.service is not loaded, so the Rex weight applies after rex server install"
		return 0
	fi
	rex_dropin_applied || rex_fail "rex.service does not list $rex_dropin in DropInPaths"
}

# rex_weight_ok succeeds when systemctl is missing, when rex.service is not
# loaded, or when rex.service reads this home's drop-in.
rex_weight_ok() {
	on_path systemctl || return 0
	[ "$(load_state rex.service)" = loaded ] || return 0
	rex_dropin_applied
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
	link_group "$repo" "$home" rex-resume
	if ! write_rex_block; then
		echo "error: $rex_dir/init.lua has the line '$rex_begin' but no '$rex_end'" >&2
		exit 1
	fi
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

# The probes. Each succeeds when its requirement holds. All of them go
# through probe.

# on_path NAME succeeds when NAME is on the probe PATH.
on_path() {
	probe command -v "$1" >/dev/null 2>&1
}

# sfy_has_up_with succeeds when sfy is missing (another row reports that) or
# lists the feature up-with, which is sfy up --with and the key with. An sfy
# without the features command lists nothing.
sfy_has_up_with() {
	on_path sfy || return 0
	probe sfy features 2>/dev/null | grep -qx up-with
}

# rex_found succeeds when bin/sfy-rex finds a Rex CLI. It uses the copy in
# this repo, so it works before install.sh links the script.
rex_found() {
	rex_bin >/dev/null
}

# commands_linked succeeds when every lagom command is linked into the home.
commands_linked() {
	group_installed "$home" commands
}

# rex_templates_linked succeeds when the Rex templates are linked into the home.
rex_templates_linked() {
	group_installed "$home" rex-templates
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

# row PROBE MESSAGE LINUX_FIX DARWIN_FIX [INSTALL] prints one line of the table.
row() {
	printf '%s|%s|%s|%s|%s\n' "$1" "$2" "$3" "$4" "${5:-}"
}

# requirements prints the table that run_check and run_install read, one row
# per line:
#   probe|message|linux fix|darwin fix|install step
# An empty fix means that OS does not need the row for --check. The install
# step is a function name, or empty when the install has nothing to do for the
# row. No field may contain "|". The probe field is a function name and at most
# one argument without spaces. It reads $home, $here, $mux, $slice and $check.
requirements() {
	apt_sandbox="sudo apt install bubblewrap socat"
	row "on_path bwrap" "bwrap is not on PATH" "$apt_sandbox" ""
	row "on_path socat" "socat is not on PATH" "$apt_sandbox" ""
	if [ "$mux" = tmux ]; then
		row "on_path tmux" "tmux is not on PATH" "sudo apt install tmux" "brew install tmux"
	else
		row "rex_found" "rex is not on PATH" \
			"install Rex, then link its CLI to /usr/local/bin/rex, or run this check with --multiplexer tmux" \
			"install the Rex app, which bin/sfy-rex finds in its app bundle, or run this check with --multiplexer tmux"
	fi
	row "commands_linked" "the lagom commands are not linked into ~/.local/bin" \
		"./install.sh" "./install.sh"
	if [ "$mux" = rex ]; then
		row "rex_templates_linked" "the Rex templates are not linked" \
			"./install.sh --rex" "./install.sh --rex"
	fi
	row "on_path claude" "claude is not on PATH" \
		"install Claude Code, then: sudo ln -s $home/.local/bin/claude /usr/local/bin/claude" \
		"install Claude Code, then put $home/.local/bin on PATH"
	row "on_path git" "git is not on PATH" "sudo apt install git" "brew install git"
	row "on_path gh" "gh is not on PATH" "sudo apt install gh" "brew install gh"
	row "on_path sfy" "sfy is not on PATH" \
		"download sfy from https://github.com/JacobJNilsson/simple-factory/releases into ~/.local/bin, see docs/new-machine.md" \
		"brew install jacobjnilsson/tap/sfy"
	row "sfy_has_up_with" "sfy lacks the feature up-with" "sfy restart --update" "brew upgrade sfy"
	row "on_path jq" "jq is not on PATH" "sudo apt install jq" "brew install jq"
	row "apparmor_ok" "AppArmor blocks user namespaces and no bwrap profile exists" \
		"sudo cp $here/apparmor/bwrap /etc/apparmor.d/bwrap && sudo apparmor_parser -r /etc/apparmor.d/bwrap" ""
	row "bwrap_ok" "the bwrap probe failed" \
		'see "Allow bwrap to create user namespaces" in docs/new-machine.md' ""
	fix="git config --global user.name NAME && git config --global user.email ID+LOGIN@users.noreply.github.com"
	row "git_identity" "no global git identity" "$fix" "$fix"
	fix="gh auth refresh -h github.com -s workflow"
	row "gh_workflow" "the gh token lacks the workflow scope" "$fix" "$fix"
	if [ "$slice" = 1 ]; then
		row "slice_ok" "agents do not run in sfy-agents.slice" \
			"machine/install.sh --slice, and upgrade sfy first if it refuses agent_prefix" "" install_slice
		row "rex_weight_ok" "rex.service lacks the CPU weight drop-in" "machine/install.sh --slice" "" install_rex_weight
	fi
	# The install ignores --multiplexer, so it always gets this row.
	if [ "$mux" = rex ] || [ "$check" = 0 ]; then
		row "rex_resume_off" "Rex can resume Claude sessions on its own" \
			"machine/install.sh" "machine/install.sh" install_rex_resume
	fi
}

# run_check reports each missing item with its fix. Exits 1 when any is missing.
# Test hooks:
#   CHECK_OS      overrides uname -s.
#   APPARMOR_DIR  overrides /etc/apparmor.d.
#   CHECK_PATH    is the PATH that probe searches and runs with: the checks,
#                 the systemctl, sfy-slice, sfy and rex calls of the install,
#                 and the id call that finds the user bus. It defaults to
#                 PATH. The script itself always runs on PATH.
run_check() {
	missing=0
	miss() {
		echo "MISSING: $1"
		echo "  fix: $2"
		missing=1
	}
	os=$(machine_os)
	# The loop reads a here-document and not a pipe, so it keeps $missing. A
	# probe that reads stdin must not consume the list, so the list is on fd 3.
	while IFS='|' read -r probe_cmd message linux_fix darwin_fix _ <&3; do
		if [ "$os" = Darwin ]; then
			fix=$darwin_fix
		else
			fix=$linux_fix
		fi
		[ -n "$fix" ] || continue
		$probe_cmd || miss "$message" "$fix"
	done 3<<EOF
$(requirements)
EOF
	tool_notes
	if [ "$missing" = 0 ]; then
		echo "ok: nothing is missing"
	fi
	exit "$missing"
}

# run_install runs the install step of each row in requirements. It ignores
# the fix fields, so a step that skips on macOS still prints its reason.
run_install() {
	while IFS='|' read -r _ _ _ _ install_step <&3; do
		[ -z "$install_step" ] || "$install_step"
	done 3<<EOF
$(requirements)
EOF
}

if [ "$check" = 1 ]; then
	run_check
fi
if [ "$skills" = 1 ]; then
	install_skills
fi
run_install
