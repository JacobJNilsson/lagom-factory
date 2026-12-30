#!/bin/sh
# Checks the skills of the lagom defaults: each folder holds a SKILL.md whose
# name line is the folder name, and the tests of each script pass.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
skills=$(dirname "$here")/defaults/skills

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

for dir in "$skills"/*/; do
	name=$(basename "$dir")
	[ -f "$dir/SKILL.md" ] || fail "skills/$name has no SKILL.md"
	grep -qx "name: $name" "$dir/SKILL.md" || fail "skills/$name/SKILL.md does not say: name: $name"
done

# -B keeps Python's cache files out of the skill folders, which sessions read.
find "$skills" -name 'test_*.py' | while read -r test; do
	python3 -I -B "$test" || fail "$test"
done

echo "ok"
