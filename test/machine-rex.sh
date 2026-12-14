#!/bin/sh
# Tests that machine/install.sh turns off Rex's Claude resume rule through a
# marked block in ~/.config/rex/init.lua. The install keeps every line outside
# the block. It leaves init.lua alone when this Rex has no resume rules, so an
# old Rex never loads a line it rejects. A fake rex stands in for the real one.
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

# bin holds the fake rex. tools holds the real tools that the fake needs and
# ends CHECK_PATH. guard holds a rex that fails and logs, so a call that skips
# probe fails the test.
mkdir "$tmp/bin" "$tmp/tools" "$tmp/guard"
for t in sh env cat; do
	ln -s "$(command -v "$t")" "$tmp/tools/$t"
done
printf '#!/bin/sh\necho "rex $*" >> "%s/stray"\nexit 1\n' "$tmp" > "$tmp/guard/rex"
chmod +x "$tmp/guard/rex"
PATH="$tmp/guard:$PATH"
# The fake rex logs each call. With OLD_REX set it acts like a Rex without
# rex.set and rejects every config file.
printf '#!/bin/sh\necho "rex $*" >> "%s/calls"\n[ -z "${OLD_REX:-}" ]\n' "$tmp" > "$tmp/bin/rex"
chmod +x "$tmp/bin/rex"

h=$tmp/home
init=$h/.config/rex/init.lua
install() {
	HOME=$h CHECK_PATH="$tmp/bin:$tmp/tools" CHECK_OS=Linux sh "$repo/machine/install.sh" --no-tools --no-skills --no-slice 2>&1
}
block='-- BEGIN lagom-factory: machine/install.sh writes this block
require("lagom")
-- END lagom-factory'

# A Rex without resume rules: one note, and init.lua and the folder keep
# their contents.
mkdir -p "$h/.config/rex"
printf 'rex.bind("C-a", "split")\n' > "$init"
out=$(OLD_REX=1 install) || bad "old Rex install failed: $out"
has "note: this Rex has no resume rules" "$out"
expect "old Rex keeps init.lua" 'rex.bind("C-a", "split")' "$(cat "$init")"
[ ! -e "$h/.config/rex/lagom.lua" ] && ok "old Rex links no lagom.lua" || bad "old Rex linked lagom.lua"
has "rex config check $repo/machine/rex/lagom.lua" "$(cat "$tmp/calls")"

# A Rex with resume rules: the block follows the operator's lines, and
# lagom.lua links to the shipped file.
out=$(install) || bad "install failed: $out"
expect "init.lua gets the block after the operator's line" "rex.bind(\"C-a\", \"split\")

$block" "$(cat "$init")"
expect "lagom.lua link target" "$repo/machine/rex/lagom.lua" "$(readlink "$h/.config/rex/lagom.lua")"
out=$(install) || bad "second install failed: $out"
has "already requires lagom" "$out"
expect "second run keeps init.lua" "rex.bind(\"C-a\", \"split\")

$block" "$(cat "$init")"

# A changed block is replaced in place, and the lines around it stay.
printf 'top\n%s\nrequire("old")\n%s\nbottom\n' "-- BEGIN lagom-factory: machine/install.sh writes this block" "-- END lagom-factory" > "$init"
out=$(install) || bad "install over a changed block failed: $out"
expect "changed block replaced in place" "top
$block
bottom" "$(cat "$init")"

# A begin marker without an end marker stops the install and keeps init.lua.
printf 'top\n%s\nmine\n' "-- BEGIN lagom-factory: machine/install.sh writes this block" > "$init"
st=0
out=$(install) || st=$?
expect "begin without end exits 1" 1 "$st"
has "but no '-- END lagom-factory'" "$out"
expect "begin without end keeps init.lua" "top
-- BEGIN lagom-factory: machine/install.sh writes this block
mine" "$(cat "$init")"

# A missing init.lua gets only the block. A symlinked init.lua stays a link.
h=$tmp/fresh
init=$h/.config/rex/init.lua
out=$(install) || bad "fresh install failed: $out"
expect "fresh init.lua holds the block" "$block" "$(cat "$init")"
h=$tmp/linked
init=$h/.config/rex/init.lua
mkdir -p "$h/.config/rex"
printf 'mine\n' > "$tmp/dotfile.lua"
ln -s "$tmp/dotfile.lua" "$init"
out=$(install) || bad "symlinked install failed: $out"
expect "symlinked init.lua stays a link" "$tmp/dotfile.lua" "$(readlink "$init")"
expect "the link target gets the block" "mine

$block" "$(cat "$tmp/dotfile.lua")"

# The install ignores --multiplexer, so tmux still gets the block.
h=$tmp/tmuxhome
out=$(HOME=$h CHECK_PATH="$tmp/bin:$tmp/tools" CHECK_OS=Linux sh "$repo/machine/install.sh" --no-tools --no-skills --no-slice --multiplexer tmux 2>&1) || bad "tmux install failed: $out"
expect "--multiplexer tmux without --check writes the block" "$block" "$(cat "$h/.config/rex/init.lua")"

# No Rex: skip and write nothing.
h=$tmp/norex
rm "$tmp/bin/rex"
out=$(install) || bad "install without rex failed: $out"
has "skipped: Rex keeps its Claude resume rule" "$out"
[ ! -e "$h/.config/rex" ] && ok "no Rex writes no config" || bad "no Rex wrote $h/.config/rex"

if [ -e "$tmp/stray" ]; then bad "stray calls: $(cat "$tmp/stray")"; else ok "no call reached a rex outside CHECK_PATH"; fi

exit $fail
