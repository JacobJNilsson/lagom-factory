#!/bin/sh
# Installs into a temporary home. Checks that lfy and the scripts land in
# ~/.local/bin, that only --rex links rex.toml into ~/.sfy/config.d, that a run
# without it keeps the link, that no config.toml and no prompt reaches ~/.sfy,
# that others cannot write defaults/, that the reviewer gets no PR-creation
# prompt, and that a second run changes nothing.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

chmod g+w "$repo/defaults"
"$repo/install.sh" "$tmp" > /dev/null

# sfy refuses a base folder that others can write.
[ -z "$(find "$repo/defaults" -prune -perm -020)" ] || fail "defaults/ stayed group-writable"

for name in lfy mdwatch sfy-rex lagom-trust lagom-lead lagom-status; do
	[ "$(readlink "$tmp/.local/bin/$name")" = "$repo/bin/$name" ] || fail "$name is not linked into ~/.local/bin"
done
rexlink="$tmp/.sfy/config.d/50-lagom-rex.toml"
[ ! -e "$rexlink" ] || fail "install without --rex linked rex.toml"

[ ! -e "$tmp/.sfy/config.toml" ] || fail "install linked config.toml into ~/.sfy"
[ ! -e "$tmp/.sfy/prompts" ] || fail "install linked prompts into ~/.sfy"

if grep -q 'gh pr create\|Creating a PR' "$repo/defaults/prompts/reviewer.d/github.md"; then
	fail "reviewer rules mention PR creation"
fi

"$repo/install.sh" --rex "$tmp" > /dev/null
[ "$(readlink "$rexlink")" = "$repo/machine/rex.toml" ] || fail "--rex did not link rex.toml into ~/.sfy/config.d"

second=$("$repo/install.sh" "$tmp")
[ "$(readlink "$rexlink")" = "$repo/machine/rex.toml" ] || fail "install without --rex changed the rex.toml link"
case "$second" in
*linked:* | *moved:*) fail "second run changed something: $second" ;;
esac

echo "ok"
