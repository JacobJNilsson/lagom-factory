#!/bin/sh
# Checks test/neutral.sh in a scratch repo. It must fail when a tracked file
# holds a listed name in any letter case, pass when none does, and skip without
# a names file.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git init -q "$tmp/repo" && cd "$tmp/repo" || exit 1
# The blank line must not count as a name, because it would match every line.
printf 'Quokka\n\n' >"$tmp/names"

fail=0
# check DESCRIPTION NAMES-FILE WANT-RC WANT-OUTPUT
check() {
	rc=0
	out=$(LAGOM_PRIVATE_NAMES=$2 sh "$here/neutral.sh" 2>&1) || rc=$?
	if [ "$rc" = "$3" ] && [ "$out" = "$4" ]; then
		echo "ok: $1"
	else
		echo "FAIL: $1 (rc=$rc, got '$out')"
		fail=1
	fi
}

echo 'nothing private' >file
git add file
check "a clean tree passes" "$tmp/names" 0 ""
# The NUL byte makes grep see a binary file, which must fail like a text file.
printf 'ask the quokka team\000\n' >>file
check "a listed name fails" "$tmp/names" 1 "file:2:ask the quokka team"
check "no names file skips" "$tmp/missing" 0 "skipped: no private-names file"

exit $fail
