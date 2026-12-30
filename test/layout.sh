#!/bin/sh
# Tests for lib/layout.sh.
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
. "$repo/lib/link.sh"
. "$repo/lib/layout.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }

groups="commands lfy rex-templates slice slice-config rex-weight rex-resume"

all=$(for g in $groups; do layout "$g"; done)

# Every source exists in the clone.
while read -r src _; do
	if [ -e "$repo/$src" ]; then ok "source exists: $src"; else bad "source missing: $src"; fi
done <<EOF
$all
EOF

# No target appears twice.
dups=$(printf '%s\n' "$all" | awk '{ print $2 }' | sort | uniq -d)
if [ -z "$dups" ]; then ok "no target twice"; else bad "targets twice: $dups"; fi

# link_group into a home with a space links each target.
home="$tmp/my home"
mkdir "$home"
for g in $groups; do
	if link_group "$repo" "$home" "$g" >/dev/null; then ok "link_group $g"; else bad "link_group $g"; fi
	if group_installed "$home" "$g"; then ok "installed after link: $g"; else bad "not installed after link: $g"; fi
done
while read -r src dst; do
	if [ "$(readlink "$home/$dst")" = "$repo/$src" ]; then ok "links $dst"; else bad "wrong link at $dst"; fi
done <<EOF
$all
EOF

# One link removed, or one link dangling, makes the group not installed.
rm "$home/.local/bin/mdwatch"
if group_installed "$home" commands; then bad "installed with a link removed"; else ok "missing link"; fi
link "$repo/bin/mdwatch" "$home/.local/bin/mdwatch" >/dev/null
group_installed "$home" commands || bad "not installed after relink"
rm "$home/.local/bin/lagom-lead"
ln -s "$tmp/gone" "$home/.local/bin/lagom-lead"
if group_installed "$home" commands; then bad "installed with a dangling link"; else ok "dangling link"; fi

# An unknown group fails.
if layout nope 2>/dev/null; then bad "unknown group succeeded"; else ok "unknown group fails"; fi

# Each ~/.local/bin/NAME that a config file or sfy-rex names is a target.
targets=$(printf '%s\n' "$all" | awk '{ print $2 }')
# shellcheck disable=SC2016
names=$(grep -oh '\(~\|\$HOME\)/\.local/bin/[A-Za-z0-9_-]*' \
	"$repo/machine/rex.toml" "$repo/machine/agents.toml" "$repo/bin/sfy-rex" |
	sed 's|^[^/]*/||' | sort -u)
while read -r path; do
	[ -n "$path" ] || continue
	if printf '%s\n' "$targets" | grep -qxF "$path"; then ok "target listed: $path"; else bad "no target for $path"; fi
done <<EOF
$names
EOF

exit "$fail"
