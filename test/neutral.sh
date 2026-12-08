#!/bin/sh
# Fails when a tracked file of the current repo holds a private name, in any
# letter case, and prints each matching line. The names, one per line, are in
# the file that $LAGOM_PRIVATE_NAMES points to, else in
# ~/.config/lagom-factory/private-names. The list stays outside the repo, so a
# machine without it, such as a CI runner, skips the check. Commit messages are
# not checked.
set -u
names=${LAGOM_PRIVATE_NAMES:-$HOME/.config/lagom-factory/private-names}
if [ ! -f "$names" ]; then
	echo "skipped: no private-names file"
	exit 0
fi
cd "$(git rev-parse --show-toplevel)" || exit 1

list=$(mktemp)
trap 'rm -f "$list"' EXIT
# grep takes a blank line as a name that every line holds.
sed '/^[[:space:]]*$/d' "$names" >"$list" || exit 1

# The output decides, not the exit status. xargs may run grep several times, and
# one run without a match hides the matches of another in the status.
matches=$(git ls-files -z | xargs -0 grep -aniHF -f "$list")
if [ -n "$matches" ]; then
	printf '%s\n' "$matches"
	exit 1
fi
