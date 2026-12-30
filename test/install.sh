#!/bin/sh
# Installs into a temporary home. Checks that the scripts land in ~/.local/bin,
# that lfy does so only where the home has an lfy already, that only --rex links
# rex.toml into ~/.sfy/config.d, that a run without it keeps the link, that the
# script prints the with line, that no config.toml and no prompt reaches ~/.sfy,
# that others cannot write defaults/, that the reviewer gets no PR-creation
# prompt, and that a second run changes nothing.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

chmod g+w "$repo/defaults"
first=$("$repo/install.sh" "$tmp")
printf '%s\n' "$first" | grep -qxF "with = [\"$repo/defaults\"]" || fail "install did not print the with line: $first"

# sfy refuses a base folder that others can write.
[ -z "$(find "$repo/defaults" -prune -perm -020)" ] || fail "defaults/ stayed group-writable"

for name in mdwatch sfy-rex lagom-trust lagom-lead lagom-status; do
	[ "$(readlink "$tmp/.local/bin/$name")" = "$repo/bin/$name" ] || fail "$name is not linked into ~/.local/bin"
done
lfy=$tmp/.local/bin/lfy
[ ! -e "$lfy" ] || fail "install linked lfy into a home that had none"
# A link into a clone that is gone still counts as an lfy.
ln -s "$tmp/gone" "$lfy"
"$repo/install.sh" "$tmp" > /dev/null
[ "$(readlink "$lfy")" = "$repo/bin/lfy" ] || fail "install did not keep the lfy link"
rexlink="$tmp/.sfy/config.d/50-lagom-rex.toml"
[ ! -e "$rexlink" ] || fail "install without --rex linked rex.toml"

[ ! -e "$tmp/.sfy/config.toml" ] || fail "install linked config.toml into ~/.sfy"
[ ! -e "$tmp/.sfy/prompts" ] || fail "install linked prompts into ~/.sfy"

if grep -q 'gh pr create\|Creating a PR' "$repo/defaults/prompts/reviewer.d/github.md"; then
	fail "reviewer rules mention PR creation"
fi

"$repo/install.sh" --rex "$tmp" > /dev/null
[ "$(readlink "$rexlink")" = "$repo/machine/rex.toml" ] || fail "--rex did not link rex.toml into ~/.sfy/config.d"

second=$("$repo/install.sh" "$tmp")
[ "$(readlink "$rexlink")" = "$repo/machine/rex.toml" ] || fail "install without --rex changed the rex.toml link"
case "$second" in
*linked:* | *moved:*) fail "second run changed something: $second" ;;
esac

# The rows below run --with, --with --check and --without. They put a fake sfy
# on PATH. It fails unless it runs in the home folder, outside any factory. In a
# home with a file named broken, it fails as sfy does on a config it cannot load.
mkdir "$tmp/fake"
cat > "$tmp/fake/sfy" <<'EOF'
#!/bin/sh
if [ -e "$HOME/broken" ]; then
	printf 'config.toml: bad key\nsecond line\n' >&2
	exit 1
fi
[ "$*" = config ] && [ "$(pwd)" = "$HOME" ] && [ -z "${SFY_HOME:-}" ]
EOF
chmod +x "$tmp/fake/sfy"
PATH=$tmp/fake:$PATH
export SFY_HOME="$tmp/some-factory"
# A home without a double slash, so that a clone inside it starts with it.
tmp=$(cd "$tmp" && pwd)
homes=0

# new_home [CONTENT] makes a home with its own clone. With CONTENT, a printf %b
# string, it also writes config.toml and keeps a copy of it in $before.
new_home() {
	homes=$((homes + 1))
	home=$tmp/home$homes
	clone=$home/clone
	config=$home/.sfy/config.toml
	before=$home/before
	line="with = [\"$clone/defaults\"]"
	mkdir -p "$clone/defaults"
	cp -R "$repo/install.sh" "$repo/lib" "$clone"
	if [ $# -gt 0 ]; then
		mkdir "$home/.sfy"
		printf '%b' "$1" > "$config"
		cp "$config" "$before"
	fi
}

# run FLAG... runs the clone's install.sh for the home and keeps its output in
# $out and its exit status in $status.
run() {
	status=0
	out=$("$clone/install.sh" "$@" "$home" 2>&1) || status=$?
}

unchanged() {
	cmp -s "$config" "$before" || fail "$1 changed config.toml: $(cat "$config")"
}

new_home
run --with
[ "$status" = 0 ] || fail "--with without a config.toml: $status $out"
[ "$(cat "$config")" = "$line" ] || fail "--with wrote: $(cat "$config")"
[ "$(ls -l "$config" | cut -c1-10)" = -rw------- ] || fail "a new config.toml is not 0600"
[ -L "$home/.local/bin/lagom-lead" ] || fail "--with did not link the commands"

# The old file has no final newline, and its group can write it.
new_home '# mine\n[models]\nwith = "a table key"'
chmod 664 "$config"
chmod g+w "$home/.sfy"
run --with
[ "$status" = 0 ] || fail "--with on a file with a table: $status $out"
{ echo "$line"; cat "$before"; } | cmp -s - "$config" || fail "--with did not keep the old bytes: $(cat "$config")"
[ "$(ls -l "$config" | cut -c1-10)" = -rw-r--r-- ] || fail "--with did not keep the mode without group write"
[ -z "$(find "$home/.sfy" -prune -perm -020)" ] || fail "--with left ~/.sfy group-writable"
[ "$(ls -A "$home/.sfy")" = config.toml ] || fail "--with left a temporary file: $(ls -A "$home/.sfy")"

new_home 'with = [ # "/no"\n  "/other",\n  "~/clone/defaults", # ]\n]\n'
run --with
[ "$status" = 0 ] || fail "--with on a file that lists the folder: $status $out"
unchanged "--with on a listed folder"

new_home 'with = ["/other"] # "~/clone/defaults"\n'
run --with
[ "$status" = 3 ] || fail "--with on an own list: $status $out"
printf '%s\n' "$out" | grep -qxF "~/.sfy/config.toml has its own with list. Add \"$clone/defaults\" to it." ||
	fail "--with did not name the folder to add: $out"
unchanged "--with on an own list"

new_home 'headless = true\n'
touch "$home/broken"
run --with
[ "$status" = 4 ] || fail "--with with a failing sfy config: $status $out"
[ "$(printf '%s\n' "$out" | tail -n 1)" = "config.toml: bad key" ] || fail "--with did not end with sfy's first line: $out"
unchanged "--with with a failing sfy config"
[ "$(ls -A "$home/.sfy")" = config.toml ] || fail "the restore left a temporary file: $(ls -A "$home/.sfy")"

new_home
touch "$home/broken"
run --with
[ "$status" = 4 ] && [ ! -e "$config" ] || fail "a failing sfy config kept a new config.toml: $status $out"

new_home 'headless = true\n'
mv "$config" "$home/dotfiles.toml"
ln -s ../dotfiles.toml "$config"
run --with
[ -L "$config" ] && [ "$(head -n 1 "$home/dotfiles.toml")" = "$line" ] || fail "--with did not write through the link: $out"

# check_row CONTENT LINE STATUS
check_row() {
	new_home "$1"
	run --with --check
	[ "$out" = "$2" ] && [ "$status" = "$3" ] || fail "--check on '$1': $status $out"
	unchanged "--check"
	[ ! -e "$home/.local" ] || fail "--check linked commands"
}
check_row 'with = ["~/clone/defaults"]\n' "with: listed" 0
check_row '[models]\nwith = "a table key"\n' "with: absent" 5
check_row 'with = ["/other"]\n' "with: own-list" 3

new_home '# mine\n[models]\n'
run --with
run --without
[ "$status" = 0 ] || fail "--without: $status $out"
unchanged "--with and then --without"

new_home 'with = ["~/clone/defaults"]\n'
mkdir -p "$home/.local/bin"
ln -s "$clone/bin/lfy" "$home/.local/bin/lfy"
run --without
[ "$status" = 0 ] || fail "--without on a line of the user: $status $out"
printf '%s\n' "$out" | grep -qF 'with = ["~/clone/defaults"]' || fail "--without did not name the line it kept: $out"
unchanged "--without on a line of the user"
[ ! -L "$home/.local/bin/lfy" ] || fail "--without kept the lfy link"
run
[ ! -L "$home/.local/bin/lfy" ] || fail "a plain install made an lfy link again"
ln -s "$tmp/other-clone/bin/lfy" "$home/.local/bin/lfy"
run --without
[ -L "$home/.local/bin/lfy" ] || fail "--without removed the lfy link of another clone"

echo "ok"
