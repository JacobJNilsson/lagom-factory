#!/bin/sh
# Tests that bin/sfy-slice runs a command in sfy-agents.slice or not at all,
# that the units hold the stated weights, and that machine/install.sh turns
# agent_prefix on only after every probe passes. They also test that the
# install links the Rex drop-in and never starts, stops or restarts a unit.
# Fakes on PATH stand in for
# systemctl, systemd-run, sfy and id, found through CHECK_PATH. A failing copy of
# each tool sits first on the normal PATH and logs its call, so a call that
# skips probe fails the test and cannot reach the real user manager.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: got $3, want $2"; fi; }
has() { case $2 in *"$1"*) ok "output has: $1" ;; *) bad "output lacks: $1 in: $2" ;; esac; }
fake() { printf '#!/bin/sh\n%s\n' "$2" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }

# A real Unix socket stands in for the user bus. Socket paths have a length
# limit, so the folder name stays short. A sandbox may forbid new sockets.
# Then a link to a socket in /run stands in, because sfy-slice only tests
# that the path is a socket.
bus=$(mktemp -d "${TMPDIR:-/tmp}/b.XXXXXX")
trap 'rm -rf "$tmp" "$bus"' EXIT
if ! python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$bus/bus" 2>/dev/null; then
	ln -s "$(find /run -maxdepth 3 -type s 2>/dev/null | head -n 1)" "$bus/bus"
fi
[ -S "$bus/bus" ] || { echo "FAIL cannot make a socket for the bus"; exit 1; }

# tools holds the real tools that the fakes need. It ends CHECK_PATH.
mkdir "$tmp/bin" "$tmp/tools" "$tmp/guard"
for t in sh env cat; do
	ln -s "$(command -v "$t")" "$tmp/tools/$t"
done
# The guard fails and logs. The install must reach these tools only through
# CHECK_PATH, which lists the fakes in $tmp/bin.
for t in systemctl systemd-run sfy rex; do
	printf '#!/bin/sh\necho "%s $*" >> "%s/stray"\nexit 1\n' "$t" "$tmp" > "$tmp/guard/$t"
	chmod +x "$tmp/guard/$t"
done
PATH="$tmp/guard:$PATH"
fake id 'echo 4242'
# systemd-run records its argv and environment, then runs the words after --.
fake systemd-run 'echo systemd-run >> "'"$tmp"'/calls"
printf "%s\n" "$@" > "'"$tmp"'/argv"
env > "'"$tmp"'/env"
[ -z "${FAKE_CGROUP:-}" ] || { echo "$FAKE_CGROUP"; exit 0; }
while [ "$1" != -- ]; do shift; done
shift
exec "$@"'

# Each flag reaches systemd-run, and the command's argument and exit code
# pass through unchanged.
weird='a "b" '\''c'\'' $HOME
d'
st=0
XDG_RUNTIME_DIR=$bus PATH="$tmp/bin:$PATH" "$repo/bin/sfy-slice" sh -c 'printf %s "$1" > "$2"; exit 7' sh "$weird" "$tmp/out" || st=$?
expect "command exit code returns" 7 "$st"
expect "argument passes unchanged" "$weird" "$(cat "$tmp/out")"
want="--user
--scope
--collect
--quiet
--no-ask-password
--expand-environment=no
--description=sfy agent
--slice=sfy-agents.slice
--
sh"
expect "systemd-run flags" "$want" "$(head -n 10 "$tmp/argv")"
grep -qx "XDG_RUNTIME_DIR=$bus" "$tmp/env" && ok "XDG_RUNTIME_DIR exported" || bad "XDG_RUNTIME_DIR not exported"

# No command: usage and exit 64.
rm -f "$tmp/calls"
st=0
PATH="$tmp/bin:$PATH" "$repo/bin/sfy-slice" 2> "$tmp/err" || st=$?
expect "no arguments exits 64" 64 "$st"
has "usage: sfy-slice" "$(cat "$tmp/err")"

# No bus: exit 69, name the path, run nothing. Without XDG_RUNTIME_DIR the
# path comes from id -u.
st=0
XDG_RUNTIME_DIR=$tmp/nobus PATH="$tmp/bin:$PATH" "$repo/bin/sfy-slice" true 2> "$tmp/err" || st=$?
expect "missing bus exits 69" 69 "$st"
has "$tmp/nobus/bus" "$(cat "$tmp/err")"
st=0
env -u XDG_RUNTIME_DIR PATH="$tmp/bin:$PATH" "$repo/bin/sfy-slice" true 2> "$tmp/err" || st=$?
expect "default bus missing exits 69" 69 "$st"
has "/run/user/4242/bus" "$(cat "$tmp/err")"
[ ! -e "$tmp/calls" ] && ok "missing bus runs nothing" || bad "missing bus ran systemd-run"

# The units: exact names and settings. sfy.slice carries the weight that
# competes with app.slice.
settings() { grep -v '^#' "$repo/machine/systemd/$1" | grep '='; }
expect "sfy.slice settings" "Description=sfy
CPUWeight=10" "$(settings sfy.slice)"
expect "sfy-agents.slice settings" "Description=sfy agents and checks
CPUWeight=10
MemoryHigh=50%" "$(settings sfy-agents.slice)"
expect "Rex drop-in settings" "Slice=app.slice
CPUWeight=200" "$(settings rex.service.d/50-lagom.conf)"

# The install. Fakes log each call to $tmp/calls.
fake systemctl 'echo "systemctl $*" >> "'"$tmp"'/calls"
case $* in
*daemon-reload*) exit "${RELOAD_STATUS:-0}" ;;
*LoadState*) [ "$6" = "${UNLOADED:-}" ] && echo not-found || echo loaded ;;
*DropInPaths*) [ -n "${NO_DROPIN:-}" ] || echo "/etc/x.conf $HOME/.config/systemd/user/rex.service.d/50-lagom.conf" ;;
esac'
fake sfy 'echo "sfy $* HOME=$HOME SFY_HOME=$SFY_HOME prefix=${SFY_NAME_PREFIX:-}" >> "'"$tmp"'/calls"
cat "$SFY_HOME/config.toml" >> "'"$tmp"'/calls"
[ -z "${SFY_REFUSES:-}" ] || { echo "unknown key agent_prefix" >&2; exit 1; }'
good=0::/user.slice/user@4242.service/sfy.slice/sfy-agents.slice/run-r1.scope
h=$tmp/home
cfg=$h/.sfy/config.d/60-lagom-agents.toml
dropin=$h/.config/systemd/user/rex.service.d/50-lagom.conf
run_install() {
	rm -f "$tmp/calls"
	HOME=$h XDG_RUNTIME_DIR=$bus FAKE_CGROUP=${FAKE_CGROUP:-$good} SFY_NAME_PREFIX=x \
		CHECK_PATH="$tmp/bin:$tmp/tools" CHECK_OS=${FAKE_OS:-Linux} sh "$repo/machine/install.sh" --no-tools --no-skills "$@" 2>&1
}
install() { run_install --slice "$@"; }

out=$(install) || bad "install failed: $out"
links=$(printf '%s\n' "$out" | sed -n 's/^linked: \([^ ]*\) .*/\1/p')
expect "five links, config after the slice, Rex drop-in last" "$h/.local/bin/sfy-slice
$h/.config/systemd/user/sfy.slice
$h/.config/systemd/user/sfy-agents.slice
$cfg
$dropin" "$links"
expect "config link target" "$repo/machine/agents.toml" "$(readlink "$cfg")"
has "systemctl --user daemon-reload" "$(cat "$tmp/calls")"
# sfy config reads a temporary home, without the factory name prefix.
line=$(grep '^sfy config' "$tmp/calls")
case $line in *"HOME=$h "*) bad "sfy config read the real home" ;; *) ok "sfy config reads a temporary home" ;; esac
case $line in *"prefix=") ok "SFY_NAME_PREFIX unset" ;; *) bad "SFY_NAME_PREFIX set: $line" ;; esac
has 'agent_prefix = ["~/.local/bin/sfy-slice"]' "$(cat "$tmp/calls")"
has "restart" "$out"
# The install never starts, stops or restarts a unit, so it cannot move a
# running Rex server.
no_unit_change() {
	if grep '^systemctl' "$tmp/calls" | grep -Eqw 'start|stop|restart'; then
		bad "$1 changed a unit: $(cat "$tmp/calls")"
	else
		ok "$1 changes no unit"
	fi
}
no_unit_change "first install"
out=$(install) || bad "second install failed"
case $out in *linked:* | *moved:*) bad "second run changed a link: $out" ;; *) ok "second run changes nothing" ;; esac

# --check --slice on the home of the first install. Other rows may fail on
# the fake machine, so each case looks only for the slice row. The check
# runs the same probes as the install, so a cgroup outside the slice or an
# sfy that refuses agent_prefix fails it although every link exists.
slice_row="MISSING: agents do not run in sfy-agents.slice"
check() { run_install --check "$@" || true; }
out=$(check --slice)
case $out in *"$slice_row"*) bad "installed home has a slice row: $out" ;; *) ok "installed home has no slice row" ;; esac
for c in UNLOADED=sfy-agents.slice "FAKE_CGROUP=0::/user.slice/x.scope" SFY_REFUSES=1; do
	out=$(export "$c"; check --slice)
	has "$slice_row" "$out"
done
out=$(check)
case $out in *"$slice_row"*) bad "check without --slice has a slice row" ;; *) ok "no --slice skips the slice row" ;; esac
out=$(FAKE_OS=Darwin check --slice)
case $out in *"sfy-agents.slice"*) bad "macOS check has a slice row" ;; *) ok "macOS skips the slice row" ;; esac
h=$tmp/no-links
mkdir -p "$h"
out=$(check --slice)
has "$slice_row" "$out"
has "fix: machine/install.sh --slice, and upgrade sfy first" "$out"
h=$tmp/home

# The Rex weight row needs the drop-in only when rex.service is loaded.
out=$(NO_DROPIN=1 check --slice)
has "MISSING: rex.service lacks the CPU weight drop-in" "$out"
has "fix: machine/install.sh --slice" "$out"
out=$(NO_DROPIN=1 UNLOADED=rex.service check --slice)
case $out in *"rex.service lacks"*) bad "unloaded rex.service has a Rex row" ;; *) ok "unloaded rex.service passes the Rex row" ;; esac
out=$(NO_DROPIN=1 check)
case $out in *"rex.service lacks"*) bad "check without --slice has a Rex row" ;; *) ok "no --slice skips the Rex row" ;; esac
out=$(NO_DROPIN=1 FAKE_OS=Darwin check --slice)
case $out in *"rex.service lacks"*) bad "macOS check has a Rex row" ;; *) ok "macOS skips the Rex row" ;; esac
mv "$tmp/bin/systemctl" "$tmp/systemctl"
out=$(UNLOADED=sfy-agents.slice NO_DROPIN=1 check --slice)
case $out in *"sfy-agents.slice"* | *"rex.service lacks"*) bad "no systemctl has a slice or Rex row: $out" ;; *) ok "no systemctl passes the slice and Rex rows" ;; esac
mv "$tmp/systemctl" "$tmp/bin/systemctl"

# Without rex.service the install links the drop-in and succeeds. With
# rex.service loaded, the unit must list the drop-in.
h=$tmp/rex-unloaded
dropin=$h/.config/systemd/user/rex.service.d/50-lagom.conf
mkdir -p "$h"
st=0
out=$(UNLOADED=rex.service install) || st=$?
expect "unloaded rex.service exits 0" 0 "$st"
expect "drop-in link target" "$repo/machine/systemd/rex.service.d/50-lagom.conf" "$(readlink "$dropin")"
has "rex server install" "$out"
no_unit_change "unloaded rex.service"
h=$tmp/rex-no-dropin
mkdir -p "$h"
st=0
out=$(NO_DROPIN=1 install) || st=$?
expect "rex.service without the drop-in exits 1" 1 "$st"
has "error: the Rex weight does not apply:" "$out"
no_unit_change "rex.service without the drop-in"

# Each failed step exits 1, names the step, and links no config.
for c in "RELOAD_STATUS=1|daemon-reload" "UNLOADED=sfy-agents.slice|sfy-agents.slice has LoadState" \
	"FAKE_CGROUP=0::/user.slice/x.scope|systemd 254" "SFY_REFUSES=1|upgrade sfy"; do
	h=$tmp/fail-${c%%=*}
	cfg=$h/.sfy/config.d/60-lagom-agents.toml
	mkdir -p "$h"
	st=0
	out=$(export "${c%%|*}"; install) || st=$?
	expect "${c%%=*} exits 1" 1 "$st"
	has "error: agents do not run in the slice:" "$out"
	has "${c#*|}" "$out"
	[ ! -e "$cfg" ] && [ ! -L "$cfg" ] && ok "${c%%=*} links no config" || bad "${c%%=*} linked the config"
done

# Each skip exits 0, prints "skipped:", calls no fake and links nothing.
skipped() {
	case $2 in *skipped:*) ok "$1 skips" ;; *) bad "$1 does not skip: $2" ;; esac
	[ ! -e "$tmp/calls" ] && ok "$1 calls no fake" || bad "$1 called: $(cat "$tmp/calls")"
	case $2 in *linked:*) bad "$1 linked: $2" ;; *) ok "$1 links nothing" ;; esac
}
h=$tmp/skip
mkdir -p "$h" "$tmp/other"
out=$(FAKE_OS=Darwin install) || bad "macOS install failed"
skipped macOS "$out"
out=$(install "$tmp/other") || bad "other home install failed"
skipped "another home" "$out"
mv "$tmp/bin/systemctl" "$tmp/systemctl"
out=$(install) || bad "install without systemctl failed"
skipped "no systemctl" "$out"
mv "$tmp/systemctl" "$tmp/bin/systemctl"

# Without --slice the install sets up no slice. It still takes --no-slice.
for flag in "" --no-slice; do
	name=${flag:-no flag}
	out=$(run_install $flag) || bad "$name: install failed: $out"
	case $out in *linked:*) bad "$name linked: $out" ;; *) ok "$name links nothing" ;; esac
	[ ! -e "$tmp/calls" ] && ok "$name calls no fake" || bad "$name called: $(cat "$tmp/calls")"
done

# No call skipped probe.
if [ -e "$tmp/stray" ]; then bad "stray calls: $(cat "$tmp/stray")"; else ok "no call reached a tool outside CHECK_PATH"; fi

exit $fail
