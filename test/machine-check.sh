#!/bin/sh
# Tests machine/install.sh --check with fake tools. The script runs on the
# normal PATH, and the probes see only the fakes in $tmp/bin (CHECK_PATH).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/aa" "$tmp/home"
fake() { printf '#!/bin/sh\n%s\n' "${2:-exit 0}" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
run() { CHECK_PATH="$tmp/bin" APPARMOR_DIR="$tmp/aa" CHECK_OS=${CHECK_OS:-Linux} /bin/sh "$here/../machine/install.sh" --check "$@" "$tmp/home" 2>&1; }
fail=0
expect() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: status $3, want $2"; fail=1; fi
}
has() { case $2 in *"$1"*) echo "ok   output has: $1";; *) echo "FAIL output lacks: $1"; fail=1;; esac; }
lacks() { case $2 in *"$1"*) echo "FAIL output has: $1"; fail=1;; *) echo "ok   output lacks: $1";; esac; }

# The TOOLS entries come from the script. The binary names are the expected
# derivation, written out by hand.
tools=$(sed -n '/^TOOLS="$/,/^"$/p' "$here/../machine/install.sh" | sed '1d;$d')
tool_bins="antislop godebt gofumpt goimports golines gopls staticcheck mermaid-ascii trim glow golangci-lint"
rex_bundle="$tmp/home/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

# Nothing installed: everything is reported.
out=$(run) && st=0 || st=$?
expect "empty machine exits 1" 1 $st
for w in "sudo apt install bubblewrap socat" "claude" "golangci-lint" "antislop" "global git identity"; do has "$w" "$out"; done
lacks "brew" "$out"

# uv is missing, with the fix.
has "is not installed in $tmp/home/.local/bin" "$out"
has "machine/install.sh (installs uv" "$out"

# Every TOOLS entry has a probe and appears in the tool fix.
for t in $tools; do has "go install $t into" "$out"; done
got=$(printf '%s\n' "$out" | sed -n 's/^MISSING: \(.*\) is not on PATH$/\1/p' | grep -Fx -e antislop -e godebt -e gofumpt -e goimports -e golines -e gopls -e staticcheck -e mermaid-ascii -e trim -e glow -e golangci-lint | sort | tr '\n' ' ')
want=$(printf '%s\n' $tool_bins | sort | tr '\n' ' ')
if [ "$got" = "$want" ]; then echo "ok   tool binary names"; else echo "FAIL tool binary names: $got, want $want"; fail=1; fi

# The tool fix names the folder that go install writes to.
has "into $tmp/home/go/bin)" "$out"
fake go 'case "$*" in "env GOBIN") echo "$GOBIN_ANSWER";; "env GOPATH") echo "'"$tmp"'/gopath";; esac'
out=$(run) && st=0 || st=$?
has "into $tmp/gopath/bin)" "$out"
out=$(GOBIN_ANSWER=/custom/gobin run) && st=0 || st=$?
has "into /custom/gobin)" "$out"

# macOS: no apt, no sudo ln, no Linux sandbox items.
out=$(CHECK_OS=Darwin run) && st=0 || st=$?
expect "empty macOS exits 1" 1 $st
lacks "apt install" "$out"
lacks "sudo ln" "$out"
lacks "bwrap" "$out"
lacks "socat" "$out"
lacks "AppArmor" "$out"
has "brew install git" "$out"
has "brew install gh" "$out"
has "install the Rex app" "$out"

# Everything present and healthy. gh sees the workflow scope only in the
# checked home.
for t in bwrap socat rex claude $tool_bins; do fake $t; done
# The fake rex logs its arguments. By default it accepts every config file
# and lists the Claude resume rule as removed. OLD_REX makes it reject every
# file, like a Rex without resume rules. REX_OUT replaces its output.
fake rex 'echo "rex $*" >> "'"$tmp"'/calls"
[ -z "${OLD_REX:-}" ] || exit 1
echo "${REX_OUT-claude removed at lagom.lua:1}"'
fake sysctl 'echo 1'
fake git 'if [ "$3" = user.name ]; then echo n; else echo e; fi'
fake gh '[ "$HOME" = "'"$tmp"'/home" ] && echo "Token scopes: repo, workflow" >&2; exit 0'
printf 'profile\n' > "$tmp/aa/bwrap"
uv_version=$(sed -n 's/^UV_VERSION=//p' "$here/../machine/install.sh")
mkdir -p "$tmp/home/.local/bin"
printf '#!/bin/sh\necho "uv 0.0.1"\n' > "$tmp/home/.local/bin/uv"
chmod +x "$tmp/home/.local/bin/uv"
out=$(run) && st=0 || st=$?
expect "another uv version exits 1" 1 $st
has "uv $uv_version is not installed" "$out"
printf '#!/bin/sh\necho "uv %s"\n' "$uv_version" > "$tmp/home/.local/bin/uv"
out=$(run) && st=0 || st=$?
expect "healthy machine exits 0" 0 $st
has "nothing is missing" "$out"
has "rex config check $(dirname "$here")/machine/rex/lagom.lua" "$(cat "$tmp/calls")"
has "rex config check $tmp/home/.config/rex/init.lua" "$(cat "$tmp/calls")"

# The Rex resume row. A Rex without resume rules passes with a note. A Rex
# that keeps the Claude rule fails on both OSes, and the tmux check skips it.
out=$(OLD_REX=1 run) && st=0 || st=$?
expect "Rex without resume rules exits 0" 0 $st
has "note: this Rex has no resume rules, so it cannot resume Claude" "$out"
for os in Linux Darwin; do
  out=$(REX_OUT="claude (built in)" CHECK_OS=$os run) && st=0 || st=$?
  expect "Rex with the Claude rule on $os exits 1" 1 $st
  has "MISSING: Rex can resume Claude sessions on its own" "$out"
  has "fix: machine/install.sh" "$out"
done
out=$(REX_OUT="claude (built in)" run --multiplexer tmux) && st=0 || st=$?
lacks "resume Claude" "$out"

# Missing profile with the sysctl on.
rm "$tmp/aa/bwrap"
out=$(run) && st=0 || st=$?
expect "missing profile exits 1" 1 $st
has "apparmor_parser -r" "$out"
printf 'profile\n' > "$tmp/aa/bwrap"

# Failing bwrap probe. The fix quotes a sentence of the page.
fake bwrap 'exit 1'
out=$(run) && st=0 || st=$?
expect "failing probe exits 1" 1 $st
has "bwrap probe failed" "$out"
quote=$(printf '%s\n' "$out" | sed -n 's/.*see "\(.*\)" in docs.*/\1/p')
if [ -n "$quote" ] && grep -qF "$quote" "$here/../docs/new-machine.md"; then
  echo "ok   the bwrap fix quotes docs/new-machine.md"
else
  echo "FAIL the bwrap fix quote '$quote' is not in docs/new-machine.md"; fail=1
fi
fake bwrap

# Missing workflow scope.
fake gh 'echo "Token scopes: repo" >&2'
out=$(run) && st=0 || st=$?
expect "no workflow scope exits 1" 1 $st
has "gh auth refresh -h github.com -s workflow" "$out"
fake gh '[ "$HOME" = "'"$tmp"'/home" ] && echo "Token scopes: repo, workflow" >&2; exit 0'

# Without Rex, the default check reports it and the tmux check does not.
rm "$tmp/bin/rex"
out=$(run) && st=0 || st=$?
expect "no rex exits 1" 1 $st
has "--multiplexer tmux" "$out"
out=$(run --multiplexer tmux) && st=0 || st=$?
expect "no tmux exits 1" 1 $st
has "tmux is not on PATH" "$out"
fake tmux
out=$(run --multiplexer tmux) && st=0 || st=$?
expect "tmux without rex exits 0" 0 $st
has "nothing is missing" "$out"

# The Rex app bundle under the checked home counts, on any OS. This Rex has
# no resume rules, so it rejects every config file.
mkdir -p "$(dirname "$rex_bundle")"
printf '#!/bin/sh\nexit 1\n' > "$rex_bundle"
chmod +x "$rex_bundle"
out=$(run) && st=0 || st=$?
expect "rex in the app bundle exits 0" 0 $st
has "nothing is missing" "$out"

# With systemctl, the slice row needs the config link, the script and both
# units loaded. macOS and --no-slice skip the row.
fake id 'echo 4242'
fake systemctl 'case $4 in
LoadState) [ "$6" = "${UNLOADED:-}" ] && echo not-found || echo loaded ;;
DropInPaths) [ -n "${NO_DROPIN:-}" ] || echo "/etc/x.conf $HOME/.config/systemd/user/rex.service.d/50-lagom.conf" ;;
esac'
out=$(run) && st=0 || st=$?
expect "no slice links exits 1" 1 $st
has "agents do not run in sfy-agents.slice" "$out"
has "fix: machine/install.sh, and upgrade sfy first" "$out"
out=$(run --no-slice) && st=0 || st=$?
expect "--no-slice skips the slice row" 0 $st
out=$(CHECK_OS=Darwin run) && st=0 || st=$?
lacks "sfy-agents.slice" "$out"
mkdir -p "$tmp/home/.sfy/config.d" "$tmp/home/.local/bin"
ln -s "$here/../machine/agents.toml" "$tmp/home/.sfy/config.d/60-lagom-agents.toml"
ln -s "$here/../bin/sfy-slice" "$tmp/home/.local/bin/sfy-slice"
out=$(run) && st=0 || st=$?
expect "slice set up exits 0" 0 $st
out=$(UNLOADED=sfy-agents.slice run) && st=0 || st=$?
expect "unloaded unit exits 1" 1 $st
has "agents do not run in sfy-agents.slice" "$out"

# The Rex weight row needs the drop-in only when rex.service is loaded.
# macOS and --no-slice skip the row.
out=$(NO_DROPIN=1 run) && st=0 || st=$?
expect "rex.service without the drop-in exits 1" 1 $st
has "rex.service lacks the CPU weight drop-in" "$out"
has "fix: machine/install.sh" "$out"
out=$(NO_DROPIN=1 UNLOADED=rex.service run) && st=0 || st=$?
expect "unloaded rex.service passes the Rex row" 0 $st
out=$(NO_DROPIN=1 run --no-slice) && st=0 || st=$?
expect "--no-slice skips the Rex row" 0 $st
out=$(NO_DROPIN=1 CHECK_OS=Darwin run) && st=0 || st=$?
lacks "rex.service" "$out"

rm "$tmp/bin/systemctl"
out=$(UNLOADED=sfy-agents.slice NO_DROPIN=1 run) && st=0 || st=$?
expect "no systemctl passes the slice and Rex rows" 0 $st

# macOS needs no bwrap, socat or AppArmor profile.
rm "$tmp/bin/bwrap" "$tmp/bin/socat" "$tmp/aa/bwrap"
out=$(run --multiplexer tmux) && st=0 || st=$?
expect "linux without bwrap exits 1" 1 $st
out=$(CHECK_OS=Darwin run --multiplexer tmux) && st=0 || st=$?
expect "macOS without bwrap exits 0" 0 $st
rm "$tmp/bin/go"
out=$(CHECK_OS=Darwin run --multiplexer tmux) && st=0 || st=$?
has "brew install go" "$out"
exit $fail
