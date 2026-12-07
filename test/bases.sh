#!/bin/sh
# Checks add_base from lib/bases.sh: it adds a folder to the bases file once and
# keeps every other line.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
. "$repo/lib/bases.sh"

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

add_base "$tmp" /one
[ "$(cat "$tmp/bases")" = /one ] || fail "new file: $(cat "$tmp/bases")"

# A line that is there already leaves the same file in place.
before=$(ls -i "$tmp/bases")
add_base "$tmp" /one
[ "$(ls -i "$tmp/bases")" = "$before" ] || fail "an existing line rewrote the file"
[ "$(cat "$tmp/bases")" = /one ] || fail "an existing line was added again: $(cat "$tmp/bases")"

# Another line stays first, also when it ends without a newline. A line that
# only contains the folder name is another folder.
printf '/one/more' >"$tmp/bases"
add_base "$tmp" /one
[ "$(cat "$tmp/bases")" = "/one/more
/one" ] || fail "another line: $(cat "$tmp/bases")"

[ "$(ls "$tmp")" = bases ] || fail "a temporary file stayed: $(ls "$tmp")"

echo "ok"
