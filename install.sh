#!/bin/sh
# Install lagom-factory's commands and machine settings. Safe to run twice.
# Usage: ./install.sh [--rex] [home]   (home defaults to $HOME)
#
# It links bin/lfy, bin/mdwatch, bin/sfy-rex and bin/lagom-trust into
# <home>/.local/bin. With --rex, it also links machine/rex.toml into
# <home>/.sfy/config.d. Without --rex, the script keeps an existing link. It
# links no config.toml and no prompt into <home>/.sfy. lfy adds defaults/ to the
# bases file of each lagom factory.
set -eu

repo=$(cd "$(dirname "$0")" && pwd)
. "$repo/lib/link.sh"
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

link "$repo/bin/lfy" "$home/.local/bin/lfy"
link "$repo/bin/mdwatch" "$home/.local/bin/mdwatch"
link "$repo/bin/sfy-rex" "$home/.local/bin/sfy-rex"
link "$repo/bin/lagom-trust" "$home/.local/bin/lagom-trust"
# The Rex templates are machine settings. They stay in ~/.sfy, which sfy reads
# as the farthest override of every factory.
if [ -n "$rex" ]; then
	link "$repo/machine/rex.toml" "$home/.sfy/config.d/50-lagom-rex.toml"
fi
