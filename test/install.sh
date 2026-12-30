#!/bin/sh
# Installs into a temporary home. Checks that the scripts land in ~/.local/bin,
# that lfy does so only where the home has an lfy already, that only --rex links
# rex.toml into ~/.sfy/config.d, that a run without it keeps the link, that the
# script prints the with line, that no config.toml and no prompt reaches ~/.sfy,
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
first=$("$repo/install.sh" "$tmp")
printf '%s\n' "$first" | grep -qxF "with = [\"$repo/defaults\"]" || fail "install did not print the with line: $first"

# sfy refuses a base folder that others can write.
[ -z "$(find "$repo/defaults" -prune -perm -020)" ] || fail "defaults/ stayed group-writable"

for name in mdwatch sfy-rex lagom-trust lagom-lead lagom-status; do
	[ "$(readlink "$tmp/.local/bin/$name")" = "$repo/bin/$name" ] || fail "$name is not linked into ~/.local/bin"
done
lfy=$tmp/.local/bin/lfy
[ ! -e "$lfy" ] || fail "install linked lfy into a home that had none"
# A link into a clone that is gone still counts as an lfy.
ln -s "$tmp/gone" "$lfy"
"$repo/install.sh" "$tmp" > /dev/null
[ "$(readlink "$lfy")" = "$repo/bin/lfy" ] || fail "install did not keep the lfy link"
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
