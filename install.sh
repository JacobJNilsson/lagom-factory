#!/bin/sh
# Install lagom-factory's commands and machine settings. Safe to run twice.
# Usage: ./install.sh [--rex] [--with [--check] | --without] [home]
#        (home defaults to $HOME)
#
# It links bin/mdwatch, bin/sfy-rex, bin/lagom-trust, bin/lagom-lead and
# bin/lagom-status into <home>/.local/bin, and bin/lfy when <home> has an lfy
# there already. With --rex, it also links machine/rex.toml into
# <home>/.sfy/config.d. Without --rex, the script keeps an existing link. It
# writes no prompt into <home>/.sfy.
#
# Without --with, it writes no config.toml and prints the line that makes each
# new factory read defaults/.
# --with          writes that line into <home>/.sfy/config.toml. Exit 3: the
#                 file has its own with list. Exit 4: sfy config failed, and
#                 the file is as before.
# --with --check  writes nothing and prints one line. Exit 0: with: listed.
#                 Exit 5: with: absent. Exit 3: with: own-list.
# --without       removes the line that --with wrote, and the lfy link into
#                 this clone. It links nothing.
set -eu

repo=$(cd "$(dirname "$0")" && pwd)
. "$repo/lib/link.sh"
. "$repo/lib/layout.sh"
. "$repo/lib/with.sh"
usage="usage: install.sh [--rex] [--with [--check] | --without] [home]"
rex=
mode=
while :; do
	case "${1:-}" in
	--rex) rex=yes ;;
	--with) mode=${mode}with ;;
	--check) mode=${mode}-check ;;
	--without) mode=${mode}without ;;
	*) break ;;
	esac
	shift
done
case $rex:$mode in
: | yes: | :with | yes:with | :with-check | :without) ;;
*)
	echo "$usage" >&2
	exit 2
	;;
esac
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
lfy=$home/.local/bin/lfy

case $mode in
with-check)
	state=$(with_state "$repo" "$home")
	echo "with: $state"
	case $state in
	listed) exit 0 ;;
	absent) exit 5 ;;
	*) exit 3 ;;
	esac
	;;
without)
	if [ -L "$lfy" ]; then
		case $(readlink "$lfy") in
		"$repo"/*)
			rm "$lfy"
			echo "removed: $lfy"
			;;
		esac
	fi
	remove_with "$repo" "$home"
	exit 0
	;;
esac

# sfy refuses a base folder that others can write, as a clone made under umask
# 002 is.
chmod go-w "$repo/defaults"

link_group "$repo" "$home" commands
# -L also finds a link into a clone that is gone.
if [ -e "$lfy" ] || [ -L "$lfy" ]; then
	link_group "$repo" "$home" lfy
fi
# The Rex templates are machine settings. They stay in ~/.sfy, which sfy reads
# as the farthest override of every factory.
if [ -n "$rex" ]; then
	link_group "$repo" "$home" rex-templates
fi

if [ "$mode" = with ]; then
	add_with "$repo" "$home"
	exit 0
fi

cat <<EOF

To give each new sfy factory the lagom defaults, $home/.sfy/config.toml needs this line.
Add it above the first [table] header. If the file has a with key, add the folder to that list.

with = ["$repo/defaults"]
EOF
