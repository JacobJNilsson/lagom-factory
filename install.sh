#!/bin/sh
# Install lagom-factory's commands and machine settings. Safe to run twice.
# Usage: ./install.sh [--rex] [home]   (home defaults to $HOME)
#
# It links bin/mdwatch, bin/sfy-rex, bin/lagom-trust, bin/lagom-lead and
# bin/lagom-status into <home>/.local/bin, and bin/lfy when <home> has an lfy
# there already. With --rex, it also links machine/rex.toml into
# <home>/.sfy/config.d. Without --rex, the script keeps an existing link. It
# writes no config.toml and no prompt into <home>/.sfy. It prints the line that
# makes each new factory read defaults/.
set -eu

repo=$(cd "$(dirname "$0")" && pwd)
. "$repo/lib/link.sh"
. "$repo/lib/layout.sh"
usage="usage: install.sh [--rex] [home]"
rex=
if [ "${1:-}" = --rex ]; then
	rex=yes
	shift
fi
case "${1:-}" in
-*)
	echo "$usage" >&2
	exit 2
	;;
esac
[ $# -le 1 ] || {
	echo "$usage" >&2
	exit 2
}
home=${1:-$HOME}

# sfy refuses a base folder that others can write, as a clone made under umask
# 002 is.
chmod go-w "$repo/defaults"

link_group "$repo" "$home" commands
# -L also finds a link into a clone that is gone.
lfy=$home/.local/bin/lfy
if [ -e "$lfy" ] || [ -L "$lfy" ]; then
	link_group "$repo" "$home" lfy
fi
# The Rex templates are machine settings. They stay in ~/.sfy, which sfy reads
# as the farthest override of every factory.
if [ -n "$rex" ]; then
	link_group "$repo" "$home" rex-templates
fi

cat <<EOF

To give each new sfy factory the lagom defaults, $home/.sfy/config.toml needs this line.
Add it above the first [table] header. If the file has a with key, add the folder to that list.

with = ["$repo/defaults"]
EOF
