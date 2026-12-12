#!/bin/sh
# Runs bin/lfy against a fake sfy that records its calls. Checks that lfy up,
# restart, register and a bare lfy name defaults/ once in the factory folder's
# bases file and remove the links of an earlier lfy, that other commands pass
# through, that SFY_HOME skips the folder step, and that the home folder, an old
# sfy and a missing sfy fail.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/empty" "$tmp/home"
# A test run inside an sfy session must not inherit its home.
unset SFY_HOME SFY_NAME_PREFIX

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

# The fake sfy prints $FEATURES for features, or exits 2 when FEATURES is unset
# and NO_FEATURES is set. It prints $FOLDER for factory-folder. It records each
# other call and the name prefix it got.
cat >"$tmp/bin/sfy" <<'STUB'
#!/bin/sh
if [ "${1:-}" = features ]; then
	if [ -n "${NO_FEATURES:-}" ]; then
		echo "sfy: unknown command features" >&2
		exit 2
	fi
	printf '%s\n' ${FEATURES-bases}
	exit 0
fi
echo "$* prefix=${SFY_NAME_PREFIX:-}" >>"$CALLS"
if [ "$1" = factory-folder ]; then
	printf '%s\n' "$FOLDER"
fi
STUB
chmod +x "$tmp/bin/sfy"

folder=$tmp/home/.sfy/factories/lfy-web
mkdir -p "$folder"
ln -s "$repo/bin/lfy" "$tmp/bin/lfy"

# run ARGS...: run lfy through a link, as install.sh sets it up.
run() {
	: >"$tmp/calls"
	CALLS="$tmp/calls" FOLDER="$folder" HOME="$tmp/home" PATH="$tmp/bin:$PATH" lfy "$@"
}

# An earlier lfy linked each defaults entry into the factory folder. A link
# stays when its entry left defaults/ since then. The notes and the link to
# another folder are the operator's own.
ln -s "$repo/defaults/config.toml" "$folder/config.toml"
ln -s "$repo/defaults/prompts" "$folder/prompts"
ln -s "$repo/defaults/gone" "$folder/gone"
ln -s "$tmp/empty" "$folder/skills"
echo mine >"$folder/notes.md"

# lfy up replaces the links with the bases file, then runs sfy up with the name
# prefix.
chmod 775 "$repo/defaults"
run up >/dev/null
[ "$(cat "$folder/bases")" = "$repo/defaults" ] || fail "bases after lfy up: $(cat "$folder/bases")"
[ "$(ls "$folder")" = "bases
notes.md
skills" ] || fail "factory folder after lfy up: $(ls "$folder")"
# sfy refuses a base folder that others can write.
mode=$(ls -ld "$repo/defaults" | cut -c1-10)
[ "$mode" = drwxr-xr-x ] || fail "mode of defaults/ after lfy up: $mode"
[ "$(cat "$tmp/calls")" = "factory-folder --create prefix=lfy-
up prefix=lfy-" ] || fail "calls of lfy up: $(cat "$tmp/calls")"

# A second run adds no line and prints nothing.
out=$(run up)
[ -z "$out" ] || fail "second run printed: $out"
[ "$(cat "$folder/bases")" = "$repo/defaults" ] || fail "bases after a second run: $(cat "$folder/bases")"

# A wrapper's own line stays next to the line that restart adds.
echo /wrapper/defaults >"$folder/bases"
run restart >/dev/null
[ "$(cat "$folder/bases")" = "/wrapper/defaults
$repo/defaults" ] || fail "bases next to a wrapper's line: $(cat "$folder/bases")"

# register and a bare lfy write the file in a new factory folder.
folder=$tmp/home/.sfy/factories/lfy-new
mkdir -p "$folder"
run register >/dev/null
[ "$(cat "$folder/bases")" = "$repo/defaults" ] || fail "register wrote no bases line"
rm "$folder/bases"
run >/dev/null
[ "$(cat "$folder/bases")" = "$repo/defaults" ] || fail "bare lfy wrote no bases line"
[ "$(sed -n 2p "$tmp/calls")" = " prefix=lfy-" ] || fail "bare lfy did not run sfy"

# Other commands pass through unchanged, with no factory-folder call.
run status --all >/dev/null
[ "$(cat "$tmp/calls")" = "status --all prefix=lfy-" ] || fail "calls of lfy status: $(cat "$tmp/calls")"

# With SFY_HOME set, lfy up runs no factory-folder call.
: >"$tmp/calls"
SFY_HOME="$tmp/home/.sfy/factories/x" CALLS="$tmp/calls" FOLDER="$folder" HOME="$tmp/home" PATH="$tmp/bin:$PATH" lfy up >/dev/null
[ "$(cat "$tmp/calls")" = "up prefix=lfy-" ] || fail "calls with SFY_HOME: $(cat "$tmp/calls")"

# An sfy without the bases feature reads no bases file, so lfy stops before it
# changes the factory folder.
folder=$tmp/home/.sfy/factories/lfy-old
mkdir -p "$folder"
ln -s "$repo/defaults/config.toml" "$folder/config.toml"
for case in "NO_FEATURES=1" "FEATURES=factories-json" "FEATURES="; do
	rc=0
	: >"$tmp/calls"
	env "$case" CALLS="$tmp/calls" FOLDER="$folder" HOME="$tmp/home" PATH="$tmp/bin:$PATH" lfy up >"$tmp/old.out" 2>&1 || rc=$?
	[ "$rc" -eq 1 ] || fail "exit code with $case is $rc"
	grep -qF "lfy: this sfy is too old, because it lacks the feature bases" "$tmp/old.out" || fail "error with $case: $(cat "$tmp/old.out")"
	[ ! -s "$tmp/calls" ] || fail "calls with $case: $(cat "$tmp/calls")"
	[ "$(ls "$folder")" = config.toml ] || fail "$case changed the folder: $(ls "$folder")"
done
(FEATURES="bases factories-json" run up >/dev/null) || fail "lfy refused an sfy with the feature bases"

# The home folder's .sfy fails and gets no bases file.
bad=$tmp/bad
mkdir -p "$bad/home/.sfy"
rc=0
: >"$tmp/calls"
CALLS="$tmp/calls" FOLDER="$bad/home/.sfy" HOME="$bad/home" PATH="$tmp/bin:$PATH" lfy up >"$tmp/bad.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || fail "lfy up in the home folder succeeded"
[ -z "$(ls "$bad/home/.sfy")" ] || fail "lfy wrote into ~/.sfy"
grep -q 'machine settings only' "$tmp/bad.out" || fail "no error text: $(cat "$tmp/bad.out")"
grep -q '^up ' "$tmp/calls" && fail "sfy up ran after the failure"

# Without sfy, lfy exits 127 with its error text.
rc=0
PATH="$tmp/empty" /bin/sh "$repo/bin/lfy" up >"$tmp/nosfy.out" 2>&1 || rc=$?
[ "$rc" -eq 127 ] || fail "exit code without sfy is $rc"
grep -q 'lfy: sfy not found on PATH' "$tmp/nosfy.out" || fail "no error text: $(cat "$tmp/nosfy.out")"

echo "ok"
