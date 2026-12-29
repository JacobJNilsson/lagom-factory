#!/bin/sh
# Install lagom-factory's commands and machine settings. Safe to run twice.
# Usage: ./install.sh [--rex] [home]   (home defaults to $HOME)
#
# It links bin/lfy, bin/mdwatch, bin/sfy-rex, bin/lagom-trust, bin/lagom-lead and
# bin/lagom-status into <home>/.local/bin. With --rex, it also links machine/rex.toml into
# <home>/.sfy/config.d. Without --rex, the script keeps an existing link. It
# links no config.toml and no prompt into <home>/.sfy. lfy adds defaults/ to the
# bases file of each lagom factory.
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
# The Rex templates are machine settings. They stay in ~/.sfy, which sfy reads
# as the farthest override of every factory.
if [ -n "$rex" ]; then
	link_group "$repo" "$home" rex-templates
fi
