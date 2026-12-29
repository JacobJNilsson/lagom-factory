#!/bin/sh
# Tests bin/lagom-trust. The detector runs on the screens in
# test/fixtures/trust. pending and accept run against a copy of the script
# whose adapters, sfy-rex and sfy-tmux, are one fake that prints a screen per
# agent and records its calls. One case runs the real sfy-rex against a fake
# rex. sync, add and check run against scratch config files in a temporary
# folder, never the real one.
set -eu
unset SFY_AGENT # accept refuses an agent, and an agent may run this test.
here=$(cd "$(dirname "$0")" && pwd)
screens=$here/fixtures/trust
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/app/bin" "$tmp/screen" "$tmp/home"
cp "$here/../bin/lagom-trust" "$tmp/app/bin/lagom-trust"
script=$tmp/app/bin/lagom-trust

fail=0
ok() { echo "ok   $1"; }
bad() {
  echo "FAIL $1"
  fail=1
}

# The fake adapter stands for sfy-rex and sfy-tmux, which take the same
# commands. It records its own name and arguments, except for which. Each file
# in $SCREENS is the pane of the agent with that name. panes prints each NAME
# with a file, capture prints the file or exits 1, and enter succeeds. With
# LIST_FAIL set, panes prints nothing, as it does when the listing fails. With
# NO_REX set, which exits 127, as sfy-rex does when it finds no Rex.
cat >"$tmp/app/bin/sfy-rex" <<'STUB'
#!/bin/sh
cmd=$1
if [ "$cmd" = which ]; then
  [ -z "${NO_REX:-}" ] || exit 127
  exit 0
fi
echo "${0##*/} $*" >>"$CALLS"
shift 3
case $cmd in
panes)
  [ -z "${LIST_FAIL:-}" ] || exit 0
  for n; do [ ! -f "$SCREENS/$n" ] || echo "$n"; done
  ;;
capture) cat "$SCREENS/$1" 2>/dev/null || exit 1 ;;
enter) ;;
keys) [ ! -f "$SCREENS/$1.next" ] || cp "$SCREENS/$1.next" "$SCREENS/$1" ;;
esac
STUB
cp "$tmp/app/bin/sfy-rex" "$tmp/app/bin/sfy-tmux"
# keys puts the pane NAME.next in place at once, so no pause needs to take time.
printf '#!/bin/sh\n' >"$tmp/bin/sleep"
chmod +x "$tmp/bin/sleep"
# sfy config --json prints $tmp/sfy-config, which stays empty unless a test
# fills it. It exits 1 when SFY_CONFIG_FAIL is set.
cat >"$tmp/bin/sfy" <<'STUB'
#!/bin/sh
echo "sfy $*" >>"${SFY_CALLS:-/dev/null}"
[ -z "${SFY_CONFIG_FAIL:-}" ] || exit 1
[ "$1" = config ] && cat "$SFY_CONFIG_OUT" 2>/dev/null
exit 0
STUB
chmod +x "$tmp/bin/sfy"
SFY_CONFIG_OUT=$tmp/sfy-config
export SFY_CONFIG_OUT
# use MULTIPLEXER PREFIX writes the sfy config --json document. The calls to
# expect name the adapter and carry the prefix, so use keeps both in $mx and
# $pfx. A run starts with rex and no prefix.
use() {
  mx=$1 pfx=$2
  jq -n --arg m "$1" --arg p "$2" '{version: 1, factory: {session_prefix: $p}, settings: {max_workers: {value: 4, source: "default"}, multiplexer: {value: $m, source: "default"}}}' >"$SFY_CONFIG_OUT"
}
use rex ""

# run DESCRIPTION EXPECTED-RC EXPECTED-CALLS ARGS...: run the script with the
# fakes and check the exit code and the recorded calls. Stdout goes to
# $tmp/out.
run() {
  desc=$1 wantrc=$2 want=$3
  shift 3
  : >"$tmp/calls"
  rc=0
  CALLS="$tmp/calls" SCREENS="$tmp/screen" SFY_HOME="$sfy_home" HOME="$tmp/home" \
    PATH="$tmp/bin:$here/fake:$PATH" sh "$script" "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
  got=$(cat "$tmp/calls")
  if [ "$rc" = "$wantrc" ] && [ "$got" = "$want" ]; then
    ok "$desc"
  else
    bad "$desc: rc=$rc calls '$got' err '$(cat "$tmp/err")'"
  fi
}

# expect_out DESCRIPTION WANT: compare the stdout of the last run.
expect_out() {
  got=$(cat "$tmp/out")
  if [ "$got" = "$2" ]; then ok "$1"; else bad "$1: got '$got'"; fi
}

# --- detect

detect_case() {
  desc=$1 file=$2 wantrc=$3 want=$4
  rc=0
  got=$(sh "$script" detect <"$file") || rc=$?
  if [ "$rc" = "$wantrc" ] && [ "$got" = "$want" ]; then ok "$desc"; else bad "$desc: rc=$rc got '$got'"; fi
}
detect_case "detect the newer dialog" "$screens/dialog.txt" 0 /home/user/src/example-repo
detect_case "detect the older dialog, folder with a space" "$screens/dialog-old.txt" 0 "/home/user/src/other repo"
detect_case "no dialog at the prompt" "$screens/prompt.txt" 1 ""
detect_case "no dialog with the cursor on No" "$screens/dialog-cursor-no.txt" 1 ""
detect_case "detect the repository dialog on No, folder on two lines" "$screens/dialog-repo-no.txt" 0 /home/user/src/example-repo-7fc0d8af
detect_case "detect the repository dialog on yes, folder on one line" "$screens/dialog-repo-yes.txt" 0 /home/user/src/example-repo
detect_case "detect the folder dialog on No, folder on two lines" "$screens/dialog-folder-no.txt" 0 /home/user/src/example-folder-7fc0d8af
detect_case "detect the folder dialog on yes, folder on one line" "$screens/dialog-folder-yes.txt" 0 /home/user/src/example-folder
{
  cat "$screens/dialog.txt"
  i=0
  while [ $i -lt 45 ]; do
    echo "output line $i"
    i=$((i + 1))
  done
} >"$tmp/scrolled.txt"
detect_case "no dialog once it scrolled away" "$tmp/scrolled.txt" 1 ""
{
  cat "$screens/dialog.txt"
  printf '\n\n\n'
} >"$tmp/blank-tail.txt"
detect_case "trailing blank lines do not hide the dialog" "$tmp/blank-tail.txt" 0 /home/user/src/example-repo

# --- pending and accept

# The default factory has no prefix, so its old windows carry the plain agent
# names that lagom-trust passes. Its windows in tasks are sfy/<agent>.
sfy_home=$tmp/home/.sfy
#
# status AGENT... writes the status.json of sfy with one task for each agent.
status() {
  mkdir -p "$sfy_home"
  jq -n '{version: 1, tasks: ($ARGS.positional | map({id: ., agents: [.]}))}' --args "$@" >"$sfy_home/status.json"
}
status worker-t1 review-t2-1 worker-t3
# The archived task worker-t4 is not in status.json, so its pane is left alone.
cp "$screens/dialog.txt" "$tmp/screen/worker-t4"
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
cp "$screens/dialog-old.txt" "$tmp/screen/review-t2-1"
cp "$screens/prompt.txt" "$tmp/screen/worker-t3"
# The main agent's pane shows a dialog too. pending and accept leave it alone.
cp "$screens/dialog.txt" "$tmp/screen/main"

# The calls that lagom-trust makes of the adapter in $mx, with the prefix $pfx.
# The empty prefix leaves two spaces in a line, as the fake records it.
cap() { echo "sfy-$mx capture --prefix $pfx $1"; }
enter() { echo "sfy-$mx enter --prefix $pfx $1"; }
panes() { echo "sfy-$mx panes --prefix $pfx $*"; }
# pending asks which agents have a pane, then captures each of those. The main
# agent has a pane too, but is never listed.
all_caps() {
  panes review-t2-1 worker-t1 worker-t3
  cap review-t2-1
  cap worker-t1
  cap worker-t3
}

run "pending lists the agents with a dialog" 0 "$(all_caps)" pending
expect_out "pending text output" "review-t2-1	/home/user/src/other repo
worker-t1	/home/user/src/example-repo"
run "pending --json" 0 "$(all_caps)" pending --json
expect_out "pending JSON output" '[{"agent":"review-t2-1","folder":"/home/user/src/other repo"},{"agent":"worker-t1","folder":"/home/user/src/example-repo"}]'

cp "$screens/prompt.txt" "$tmp/screen/worker-t1"
cp "$screens/prompt.txt" "$tmp/screen/review-t2-1"
run "pending with no dialog" 0 "$(all_caps)" pending --json
expect_out "pending JSON with no dialog" '[]'
run "pending text with no dialog" 0 "$(all_caps)" pending
expect_out "pending text with no dialog prints nothing" ""
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
cp "$screens/dialog-old.txt" "$tmp/screen/review-t2-1"

# Agents of tasks without a pane outnumber the panes. Only a listed pane costs
# a capture.
ended=$(seq -f 'worker-t%g' 100 149)
# shellcheck disable=SC2086
status worker-t1 review-t2-1 worker-t3 $ended
# shellcheck disable=SC2086
names=$(printf '%s\n' review-t2-1 worker-t1 worker-t3 $ended | LC_ALL=C sort | tr '\n' ' ')
# shellcheck disable=SC2086
run "pending captures no agent without a pane" 0 "$(panes $names)
$(cap review-t2-1)
$(cap worker-t1)
$(cap worker-t3)" pending --json
expect_out "pending JSON with ended agents" '[{"agent":"review-t2-1","folder":"/home/user/src/other repo"},{"agent":"worker-t1","folder":"/home/user/src/example-repo"}]'
status worker-t1 review-t2-1 worker-t3

LIST_FAIL=1
export LIST_FAIL
run "pending lists nothing when the listing fails" 0 "$(panes review-t2-1 worker-t1 worker-t3)" pending --json
expect_out "pending JSON when the listing fails" '[]'
unset LIST_FAIL
NO_REX=1
export NO_REX
run "pending exits 3 when Rex is not found" 3 "" pending --json
unset NO_REX
cp "$screens/prompt.txt" "$tmp/screen/review-t2-1"

run "accept sends one enter" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
run "accept refused when the folder differs" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/other-repo
cp "$screens/prompt.txt" "$tmp/screen/worker-t1"
run "accept refused when the dialog is gone" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/example-repo
cp "$screens/dialog-cursor-no.txt" "$tmp/screen/worker-t1"
run "accept refused with the cursor on No" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/example-repo
cp "$screens/dialog-repo-no.txt" "$tmp/screen/worker-t1"
run "pending lists the repository dialog with the cursor on No" 0 "$(all_caps)" pending
expect_out "pending prints the joined folder" "worker-t1	/home/user/src/example-repo-7fc0d8af"
down() { echo "sfy-$mx keys --prefix $pfx $1 down"; }
repo=/home/user/src/example-repo-7fc0d8af
sed -e 's/❯ No, exit/  No, exit/' -e 's/  Yes, I trust/❯ Yes, I trust/' \
  "$screens/dialog-repo-no.txt" >"$tmp/moved.txt"
sed "s|/home/user/src/example-repo|$repo|" "$screens/dialog.txt" >"$tmp/other-wording.txt"

run "accept refused before the key when the folder differs" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/other-repo
cp "$tmp/moved.txt" "$tmp/screen/worker-t1.next"
run "accept moves the cursor to yes, then sends one enter" 0 "$(cap worker-t1)
$(down worker-t1)
$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 "$repo"
expect_out "accept says that it accepted" "accepted: worker-t1 $repo"
cp "$screens/dialog-repo-no.txt" "$tmp/screen/worker-t1"
mx=tmux
run "tmux accept moves the cursor to yes" 0 "$(cap worker-t1)
$(down worker-t1)
$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 "$repo" --multiplexer tmux
mx=rex
folder=/home/user/src/example-folder-7fc0d8af
cp "$screens/dialog-folder-no.txt" "$tmp/screen/worker-t1"
sed -e 's/❯ No, exit/  No, exit/' -e 's/  Yes, I trust/❯ Yes, I trust/' \
  "$screens/dialog-folder-no.txt" >"$tmp/screen/worker-t1.next"
run "accept moves to yes in the folder dialog, then sends one enter" 0 "$(cap worker-t1)
$(down worker-t1)
$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 "$folder"

five_looks="$(cap worker-t1)
$(down worker-t1)
$(cap worker-t1)
$(cap worker-t1)
$(cap worker-t1)
$(cap worker-t1)
$(cap worker-t1)"
no_enter() { # DESCRIPTION SCREEN-AFTER-DOWN
  cp "$screens/dialog-repo-no.txt" "$tmp/screen/worker-t1"
  cp "$2" "$tmp/screen/worker-t1.next"
  run "no enter when $1" 1 "$five_looks" accept worker-t1 "$repo"
  if [ "$(cat "$tmp/err")" = "lagom-trust: the cursor of worker-t1 did not move to yes" ]; then ok "the refusal says so when $1"; else bad "stderr when $1: $(cat "$tmp/err")"; fi
}
no_enter "the cursor does not move" "$screens/dialog-repo-no.txt"
no_enter "the dialog goes away" "$screens/prompt.txt"
no_enter "the folder differs after down" "$screens/dialog-repo-yes.txt"
no_enter "another dialog shows after down" "$tmp/other-wording.txt"

# A fake date adds two seconds at each call, as a slow multiplexer would.
printf '#!/bin/sh\necho x >>"$0.log"\necho $(($(wc -l <"$0.log") * 2))\n' >"$tmp/bin/date"
chmod +x "$tmp/bin/date"
cp "$screens/dialog-repo-no.txt" "$tmp/screen/worker-t1"
rm "$tmp/screen/worker-t1.next"
run "accept stops looking when its time is up" 1 "$(cap worker-t1)
$(down worker-t1)
$(cap worker-t1)
$(cap worker-t1)" accept worker-t1 "$repo"
rm "$tmp/bin/date"

export SFY_AGENT=worker-t9
run "accept refuses an agent before any call" 1 "" accept worker-t1 "$repo"
if [ "$(cat "$tmp/err")" = "lagom-trust: a person accepts trust, not an agent" ]; then ok "the refusal names who accepts"; else bad "agent error: $(cat "$tmp/err")"; fi
unset SFY_AGENT
cp "$screens/dialog-repo-yes.txt" "$tmp/screen/worker-t1"
run "accept sends one enter with the repository dialog on yes" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
run "accept refused for an unknown agent" 2 "" accept worker-t99 /home/user/src/example-repo
run "accept refused for the main agent" 2 "" accept main /home/user/src/example-repo
rm "$tmp/screen/worker-t1"
run "accept fails when the pane is missing" 3 "$(cap worker-t1)" accept worker-t1 /home/user/src/example-repo
run "accept needs two arguments" 64 "" accept worker-t1
run "accept refused for an archived task" 2 "" accept worker-t4 /home/user/src/example-repo

# A missing status.json, or one with another version, lists no agent.
mv "$sfy_home/status.json" "$tmp/status.json"
run "pending with no status.json" 0 "sfy-rex panes --prefix " pending --json
expect_out "pending JSON with no status.json" '[]'
if [ "$(cat "$tmp/err")" = "lagom-trust: no agents, $sfy_home/status.json is missing or has another version" ]; then ok "a missing status.json gives one line on stderr"; else bad "stderr: $(cat "$tmp/err")"; fi
run "accept with no status.json" 2 "" accept worker-t1 /home/user/src/example-repo
printf '{"version":2,"tasks":[{"id":"t1","agents":["worker-t1"]}]}\n' >"$sfy_home/status.json"
run "accept with another status.json version" 2 "" accept worker-t1 /home/user/src/example-repo
mv "$tmp/status.json" "$sfy_home/status.json"

# The multiplexer comes from the flag, else from sfy config, else it is rex.
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
mx=tmux
run "tmux accept by flag" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo --multiplexer tmux
mx=rex
use tmux ""
run "tmux pending from sfy config" 0 "$(all_caps)" pending --json
expect_out "tmux pending JSON" '[{"agent":"worker-t1","folder":"/home/user/src/example-repo"}]'
SFY_CONFIG_FAIL=1
export SFY_CONFIG_FAIL
run "tmux accept without a known prefix calls no adapter" 3 "" accept worker-t1 /home/user/src/example-repo --multiplexer tmux
unset SFY_CONFIG_FAIL
use "" ""
mx=rex
# A config.toml in the factory folder no longer decides. sfy config does.
printf 'multiplexer = "tmux"\n' >"$sfy_home/config.toml"
run "rex stays the default without a multiplexer" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
rm "$sfy_home/config.toml"
use rex ""
run "rex from sfy config" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
SFY_CONFIG_FAIL=1
export SFY_CONFIG_FAIL
run "a failed sfy config stops rex with the pane error" 3 "" accept worker-t1 /home/user/src/example-repo
if [ "$(cat "$tmp/err")" = "lagom-trust: cannot capture the pane of worker-t1" ]; then ok "the pane error names the agent"; else bad "pane error: $(cat "$tmp/err")"; fi
unset SFY_CONFIG_FAIL
# A document of another version acts as a failed sfy config.
use rex ""
jq '.version = 2' "$SFY_CONFIG_OUT" >"$tmp/config-v2" && mv "$tmp/config-v2" "$SFY_CONFIG_OUT"
run "accept with another sfy config version calls no adapter" 3 "" accept worker-t1 /home/user/src/example-repo
use rex ""

# The prefix of sfy config goes to the adapter, which finds the pane with it.
use tmux lfy-app-
status worker-t1
run "pending passes the prefix to the adapter" 0 "$(panes worker-t1)
$(cap worker-t1)" pending
expect_out "pending prints the agent as sfy names it" "worker-t1	/home/user/src/example-repo"
run "accept passes the prefix to the adapter" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
use rex work-
status work-worker-t5
cp "$screens/dialog.txt" "$tmp/screen/work-worker-t5"
run "accept passes the prefix to sfy-rex" 0 "$(cap work-worker-t5)
$(enter work-worker-t5)" accept work-worker-t5 /home/user/src/example-repo
use rex ""

# A link in another folder, as install.sh makes, finds both adapters in the
# folder of the real script.
mkdir "$tmp/linked"
ln -s "$script" "$tmp/linked/lagom-trust"
script=$tmp/linked/lagom-trust
status worker-t1
run "a linked lagom-trust finds sfy-rex" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
use tmux ""
run "a linked lagom-trust finds sfy-tmux" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
use rex ""
script=$tmp/app/bin/lagom-trust
status worker-t1 review-t2-1 worker-t3

# The real sfy-rex runs with a fake rex, so a mismatch between the arguments of
# pane and the ones that sfy-rex takes shows. The fake rex of test/fake answers
# block ls with the reply of one labelled block and capture with a trust dialog.
mkdir "$tmp/joined" "$tmp/panes"
cp "$here/../bin/lagom-trust" "$here/../bin/sfy-rex" "$tmp/joined"
mkdir -p "$tmp/panes/tasks/sfy"
cp "$here/fixtures/rex/block-ls-one-labelled.json" "$tmp/panes/tasks/t1-sfy"
PANES=$tmp/panes CAPTURE_OUT=$(cat "$here/fixtures/trust/dialog.txt")
export PANES CAPTURE_OUT
script=$tmp/joined/lagom-trust
block=block:00000000-0000-7000-8000-000000000001
look="--autostart=false block ls -s tasks -w t1-sfy --json"
run "accept sends one send-key to the block of the real sfy-rex" 0 "$look
--autostart=false capture -s tasks -b $block --unwrap --trim
$look
--autostart=false send-key -b $block enter" accept worker-t1 /home/user/src/example-repo
script=$tmp/joined/sfy-rex
run "the real sfy-rex sends a key with --prefix" 0 "$look
--autostart=false send-key -b $block down" keys --prefix "" worker-t1 down
script=$tmp/app/bin/lagom-trust

# --- sync and add

# The scratch file is not named .claude.json, so no test can touch the real one.
cfg=$tmp/scratch-config.json
git_q() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@" >/dev/null 2>&1; }
src=$tmp/src/app
mkdir -p "$src"
git_q -C "$src" init
git_q -C "$src" commit --allow-empty -m init
src=$(cd "$src" && pwd -P)
sfy_home=$tmp/factory2
mkdir -p "$sfy_home/work" "$sfy_home/repos" "$sfy_home/tasks/t1" "$sfy_home/tasks/t2" "$sfy_home/tasks/t3"
git_q -C "$src" worktree add "$sfy_home/work/t1" -b task-t1
mkdir "$sfy_home/work/t2"
clone=$sfy_home/repos/lib-0a1b2c
git_q clone "$src" "$clone"
other=$tmp/src/other
mkdir -p "$other/sub"
git_q -C "$other" init
other=$(cd "$other" && pwd -P)
printf '# A task\n\n## Repo\n\n%s\n\n## Type\n\nfeat\n' "$other/sub" >"$sfy_home/tasks/t1/task.md"
printf '# Gone\n\n## Repo\n\n%s\n' "$tmp/src/gone" >"$sfy_home/tasks/t2/task.md"
printf '# Research\n\nNo repo.\n' >"$sfy_home/tasks/t3/task.md"
work=$(cd "$sfy_home/work" && pwd -P)
clone=$(cd "$clone" && pwd -P)

cat >"$cfg" <<'JSON'
{
  "numStartups": 12,
  "projects": {
    "/kept/project": {
      "allowedTools": [],
      "hasTrustDialogAccepted": false
    }
  },
  "theme": "dark"
}
JSON
chmod 600 "$cfg"

# sync_run DESCRIPTION EXPECTED-RC ARGS...: run with the factory and the scratch config.
sync_run() {
  desc=$1 wantrc=$2
  shift 2
  rc=0
  SFY_HOME="$sfy_home" HOME="$tmp/home" sh "$script" "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
  if [ "$rc" = "$wantrc" ]; then ok "$desc"; else bad "$desc: rc=$rc err '$(cat "$tmp/err")'"; fi
}

sync_run "sync" 0 sync --config "$cfg"
trusted=$(jq -r '.projects | to_entries[] | select(.value.hasTrustDialogAccepted == true) | .key' "$cfg" | sort)
want=$(printf '%s\n' "$clone" "$other" "$src" "$work" | sort)
if [ "$trusted" = "$want" ]; then ok "sync trusts the task repo, the clone, the worktree's checkout and work"; else bad "sync trusted '$trusted', want '$want'"; fi
if jq -e '.numStartups == 12 and .theme == "dark" and .projects["/kept/project"] == {"allowedTools": [], "hasTrustDialogAccepted": false}' "$cfg" >/dev/null; then
  ok "sync keeps every other key"
else
  bad "sync lost a key: $(cat "$cfg")"
fi
if grep -q "skipped $tmp/src/gone" "$tmp/err"; then ok "sync notes a Repo that is gone"; else bad "sync did not note the missing Repo: $(cat "$tmp/err")"; fi
mode=$(ls -l "$cfg" | cut -c1-10)
if [ "$mode" = "-rw-------" ]; then ok "sync keeps the file mode"; else bad "sync changed the mode to $mode"; fi
if ls "$tmp" | grep -q lagom-trust; then bad "sync left a temporary file"; else ok "sync leaves no temporary file"; fi

before=$(cksum <"$cfg")
sync_run "sync again" 0 sync --config "$cfg"
if [ "$(cksum <"$cfg")" = "$before" ] && ! grep -q '^trusted:' "$tmp/out"; then ok "sync is idempotent"; else bad "second sync changed the file"; fi

new=$tmp/src/new
mkdir -p "$new"
git_q -C "$new" init
new=$(cd "$new" && pwd -P)
LAGOM_TRUST_CONFIG=$cfg sync_run "add by env" 0 add "$new"
if jq -e --arg p "$new" '.projects[$p].hasTrustDialogAccepted == true and .numStartups == 12' "$cfg" >/dev/null; then ok "add trusts one repo"; else bad "add did not trust $new"; fi
sync_run "add a worktree" 0 add "$sfy_home/work/t1" --config "$cfg"
expect_out "add a worktree marks its main checkout" "ok: $src is trusted"

missing=$tmp/new-dir/scratch.json
sync_run "add creates a missing config" 0 add "$new" --config "$missing"
if jq -e --arg p "$new" '.projects[$p].hasTrustDialogAccepted == true' "$missing" >/dev/null; then ok "add writes a new config"; else bad "new config: $(cat "$missing")"; fi

printf '{ not json' >"$tmp/broken.json"
sync_run "add refuses a broken config" 1 add "$new" --config "$tmp/broken.json"
if [ "$(cat "$tmp/broken.json")" = "{ not json" ]; then ok "add leaves a broken config as it was"; else bad "add changed the broken config"; fi
sync_run "add refuses a missing folder" 1 add "$tmp/nothing" --config "$cfg"

# --- the config lock

# no_lock DESCRIPTION CONFIG: check that no lock is left next to CONFIG.
no_lock() {
  if [ -e "$2.lock" ]; then bad "$1 left a lock"; else ok "$1 leaves no lock"; fi
}
no_lock "add" "$missing"
no_lock "add with invalid JSON" "$tmp/broken.json"

lockcfg=$tmp/lock-config.json
printf '{}\n' >"$lockcfg"
# The fake sleep stands for the holder of the lock: it releases the lock while
# add waits for it.
mkdir "$tmp/release" "$lockcfg.lock"
cat >"$tmp/release/sleep" <<STUB
#!/bin/sh
rmdir "$lockcfg.lock"
STUB
chmod +x "$tmp/release/sleep"
old_path=$PATH
PATH=$tmp/release:$PATH
sync_run "add waits for a lock" 0 add "$new" --config "$lockcfg"
PATH=$old_path
expect_out "add marks after the lock goes away" "trusted: $new"
no_lock "add after a wait" "$lockcfg"

printf '{}\n' >"$lockcfg"
mkdir -p "$lockcfg.lock"
LAGOM_TRUST_LOCK_WAIT=0
export LAGOM_TRUST_LOCK_WAIT
sync_run "add gives up on a held lock" 1 add "$new" --config "$lockcfg"
unset LAGOM_TRUST_LOCK_WAIT
if grep -qF "another process holds the lock on $lockcfg; try again" "$tmp/err"; then ok "add says who holds the lock"; else bad "stderr: $(cat "$tmp/err")"; fi
if [ "$(cat "$lockcfg")" = "{}" ] && [ -d "$lockcfg.lock" ]; then ok "add leaves the config and the other lock"; else bad "add changed the config or removed the lock"; fi
rmdir "$lockcfg.lock" 2>/dev/null || true

# The fake mv signals the script while the script holds the lock.
mkdir "$tmp/signal"
cat >"$tmp/signal/mv" <<'STUB'
#!/bin/sh
kill -TERM "$PPID"
STUB
chmod +x "$tmp/signal/mv"
PATH=$tmp/signal:$PATH
sync_run "add stops on a signal" 143 add "$new" --config "$lockcfg"
PATH=$old_path
no_lock "add after a signal" "$lockcfg"

# --- check

# A repo with a subfolder and a worktree, a plain folder that holds a subfolder
# and a repo, and a loose plain folder. The config marks the repo and the plain
# folder.
mkdir -p "$tmp/check/repo/sub" "$tmp/check/plain/child" "$tmp/check/plain/repo" "$tmp/check/loose"
checked=$(cd "$tmp/check" && pwd -P)
git_q -C "$checked/repo" init
git_q -C "$checked/repo" commit --allow-empty -m init
git_q -C "$checked/repo" worktree add "$checked/wt" -b task-check
git_q -C "$checked/plain/repo" init
checkcfg=$tmp/check-config.json
jq -n '{projects: ($ARGS.positional | map({key: ., value: {hasTrustDialogAccepted: true}}) | from_entries)}' \
  --args "$checked/repo" "$checked/plain" >"$checkcfg"
# The old time of the config and the held lock show a write or a wait for the lock.
touch -t 200001010000 "$checkcfg"
touch -t 200001010001 "$tmp/after-config"
before=$(cksum <"$checkcfg")
mkdir "$checkcfg.lock"

# check_case DESCRIPTION EXPECTED-RC FOLDER NAMED-FOLDER [CONFIG]
check_case() {
  word=trusted
  [ "$2" = 0 ] || word="not trusted"
  sync_run "check $1" "$2" check "$3" --config "${5:-$checkcfg}"
  expect_out "check $1 names the folder" "$word: $4"
}
check_case "a marked repo root" 0 "$checked/repo" "$checked/repo"
check_case "a folder inside the repo" 0 "$checked/repo/sub" "$checked/repo"
check_case "a worktree of the repo" 0 "$checked/wt" "$checked/repo"
check_case "a repo below a marked plain folder" 5 "$checked/plain/repo" "$checked/plain/repo"
check_case "a plain folder below a marked plain folder" 0 "$checked/plain/child" "$checked/plain/child"
check_case "an unmarked folder" 5 "$checked/loose" "$checked/loose"
check_case "without a config file" 5 "$checked/repo" "$checked/repo" "$tmp/no-config.json"
if [ ! -e "$tmp/no-config.json" ]; then ok "check makes no config file"; else bad "check made a config file"; fi
if [ "$(cksum <"$checkcfg")" = "$before" ] && [ -z "$(find "$checkcfg" -newer "$tmp/after-config")" ]; then
  ok "check leaves the bytes and the time of the config"
else
  bad "check wrote the config"
fi
rmdir "$checkcfg.lock"
no_lock "check" "$checkcfg"

sync_run "add before check" 0 add "$checked/loose" --config "$checkcfg"
check_case "after add" 0 "$checked/loose" "$checked/loose"
sync_run "check refuses a broken config" 1 check "$checked/repo" --config "$tmp/broken.json"
sync_run "check refuses a missing folder" 1 check "$tmp/nothing" --config "$checkcfg"
sync_run "check needs a folder" 64 check

# --- git links
#
# sync and add trust a repo only through git links that agree. A worktree's
# .git file must name a git folder whose gitdir file names that .git file
# again. A .git file that names a .git folder must sit inside that repo.
# Other folders keep the result they had before the check.

# expect_root DESCRIPTION WANT: check that the last add marked WANT.
expect_root() {
  got=$(sed -e 's/^trusted: //' -e 's/^ok: \(.*\) is trusted$/\1/' "$tmp/out")
  if [ "$got" = "$2" ]; then ok "$1"; else bad "$1: got '$got', want '$2'"; fi
}

# expect_skip DESCRIPTION DIR: check that the last run noted DIR as skipped.
expect_skip() {
  if grep -Fqx "lagom-trust: skipped $2: its git link does not match its repo" "$tmp/err"; then
    ok "$1"
  else
    bad "$1: err '$(cat "$tmp/err")'"
  fi
}

# Two empty repos that no task uses. work/t4 has a .git file that names the
# first one's .git folder. work/t5 has a .git file that names a worktree
# folder of the second one, whose gitdir file names another folder.
spare=$tmp/src/spare
spare2=$tmp/src/spare2
mkdir -p "$spare" "$spare2" "$sfy_home/work/t4" "$sfy_home/work/t5" "$tmp/elsewhere"
git_q -C "$spare" init
git_q -C "$spare2" init
spare=$(cd "$spare" && pwd -P)
spare2=$(cd "$spare2" && pwd -P)
printf 'gitdir: %s/.git\n' "$spare" >"$sfy_home/work/t4/.git"
mkdir -p "$spare2/.git/worktrees/t5"
printf '../..\n' >"$spare2/.git/worktrees/t5/commondir"
printf 'ref: refs/heads/main\n' >"$spare2/.git/worktrees/t5/HEAD"
printf '%s/.git\n' "$tmp/elsewhere" >"$spare2/.git/worktrees/t5/gitdir"
printf 'gitdir: %s/.git/worktrees/t5\n' "$spare2" >"$sfy_home/work/t5/.git"
t4=$(cd "$sfy_home/work/t4" && pwd -P)
t5=$(cd "$sfy_home/work/t5" && pwd -P)

cfg2=$tmp/scratch-config2.json
printf '{}\n' >"$cfg2"
sync_run "sync with mismatched links" 0 sync --config "$cfg2"
trusted=$(jq -r '.projects | keys[]' "$cfg2" | sort)
if [ "$trusted" = "$want" ]; then ok "sync trusts the other folders and neither spare repo"; else bad "sync trusted '$trusted', want '$want'"; fi
expect_skip "sync notes a .git file that names another repo" "$t4"
expect_skip "sync notes a worktree whose back link differs" "$t5"

before=$(cksum <"$cfg")
sync_run "add refuses a .git file that names another repo" 1 add "$sfy_home/work/t4" --config "$cfg"
expect_skip "add notes the .git file" "$t4"
sync_run "add refuses a wrong back link" 1 add "$sfy_home/work/t5" --config "$cfg"
expect_skip "add notes the back link" "$t5"
sync_run "check refuses a wrong back link" 1 check "$sfy_home/work/t5" --config "$cfg"
expect_skip "check notes the back link" "$t5"
if [ "$(cksum <"$cfg")" = "$before" ]; then ok "a refused add leaves the config unchanged"; else bad "a refused add changed the config"; fi
rm -r "$sfy_home/work/t4" "$sfy_home/work/t5"

# A main checkout whose .git folder holds a commondir file that names a second
# repo. The key stays the checkout.
main=$tmp/src/main
mkdir -p "$main"
git_q -C "$main" init
main=$(cd "$main" && pwd -P)
printf '%s/.git\n' "$spare" >"$main/.git/commondir"
sync_run "add a checkout with a commondir file" 0 add "$main" --config "$cfg"
expect_root "commondir does not change the key" "$main"

# A worktree whose two links hold relative paths, as git 2.48 and newer can
# write them.
rel=$(dirname "$src")/wt-rel
git_q -C "$src" worktree add "$rel" -b task-rel
printf 'gitdir: ../app/.git/worktrees/wt-rel\n' >"$rel/.git"
printf '../../../../wt-rel/.git\n' >"$src/.git/worktrees/wt-rel/gitdir"
sync_run "add a worktree with relative links" 0 add "$rel" --config "$cfg"
expect_root "a relative worktree marks its main checkout" "$src"

mkdir "$src/sub"
sync_run "add a subfolder" 0 add "$src/sub" --config "$cfg"
expect_root "a subfolder marks its repo" "$src"

super=$tmp/src/super
mkdir -p "$super"
git_q -C "$super" init
git_q -C "$super" -c protocol.file.allow=always submodule add "$src" mod
super=$(cd "$super" && pwd -P)
sync_run "add a submodule" 0 add "$super/mod" --config "$cfg"
expect_root "a submodule marks itself" "$super/mod"

bare=$tmp/src/bare.git
git_q init --bare "$bare"
bare=$(cd "$bare" && pwd -P)
sync_run "add a bare repo" 0 add "$bare" --config "$cfg"
expect_root "a bare repo marks itself" "$bare"

spaced="$tmp/src/with space"
mkdir -p "$spaced"
git_q -C "$spaced" init
git_q -C "$spaced" commit --allow-empty -m init
spaced=$(cd "$spaced" && pwd -P)
git_q -C "$spaced" worktree add "$tmp/src/space wt" -b task-space
sync_run "add a worktree of a repo with spaces" 0 add "$tmp/src/space wt" --config "$cfg"
expect_root "a path with spaces marks its main checkout" "$spaced"

# A fake git records its arguments and the GIT_ variables it sees, one line
# per call, then runs the real git. sync runs with git variables set, and
# each recorded call must carry the fixed settings and none of them.
real_git=$(command -v git)
mkdir "$tmp/gitbin"
cat >"$tmp/gitbin/git" <<'STUB'
#!/bin/sh
{
  printf 'git'
  for a in "$@"; do printf ' %s' "$a"; done
  printf ' ENV '
  env | grep '^GIT_' | sort | tr '\n' ' '
  echo
} >>"$TRUST_GIT_LOG"
exec "$TRUST_REAL_GIT" "$@"
STUB
chmod +x "$tmp/gitbin/git"
: >"$tmp/git.log"
rc=0
TRUST_GIT_LOG=$tmp/git.log TRUST_REAL_GIT=$real_git PATH="$tmp/gitbin:$PATH" \
  GIT_DIR=$tmp/nowhere GIT_WORK_TREE=$tmp/nowhere GIT_INDEX_FILE=$tmp/nowhere \
  GIT_COMMON_DIR=$tmp/nowhere GIT_OBJECT_DIRECTORY=$tmp/nowhere \
  GIT_ALTERNATE_OBJECT_DIRECTORIES=$tmp/nowhere GIT_NAMESPACE=x GIT_PREFIX=x \
  GIT_CONFIG_PARAMETERS="'user.name'='x'" GIT_CONFIG_COUNT=0 \
  GIT_CONFIG_NOSYSTEM=0 GIT_TERMINAL_PROMPT=1 \
  SFY_HOME="$sfy_home" HOME="$tmp/home" sh "$script" sync --config "$cfg2" >"$tmp/out" 2>"$tmp/err" || rc=$?
if [ "$rc" = 0 ]; then ok "sync with git variables set"; else bad "sync with git variables set: rc=$rc err '$(cat "$tmp/err")'"; fi
calls=$(wc -l <"$tmp/git.log")
prefix="git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c protocol.file.allow=never -c protocol.ext.allow=never -c credential.helper= -c core.sshCommand=false -C "
with_prefix=$(grep -c -F -- "$prefix" "$tmp/git.log" || true)
with_env=$(grep -F ' GIT_CONFIG_NOSYSTEM=1 ' "$tmp/git.log" | grep -c -F ' GIT_TERMINAL_PROMPT=0 ' || true)
inherited=$(grep -c -E ' (GIT_DIR|GIT_WORK_TREE|GIT_INDEX_FILE|GIT_COMMON_DIR|GIT_OBJECT_DIRECTORY|GIT_ALTERNATE_OBJECT_DIRECTORIES|GIT_NAMESPACE|GIT_PREFIX|GIT_CONFIG_PARAMETERS|GIT_CONFIG_COUNT)=' "$tmp/git.log" || true)
if [ "$calls" -gt 0 ] && [ "$with_prefix" = "$calls" ] && [ "$with_env" = "$calls" ] && [ "$inherited" = 0 ]; then
  ok "every git call has the fixed settings and no inherited git variable ($calls calls)"
else
  bad "git calls: $calls, with settings $with_prefix, with env $with_env, with inherited variables $inherited: $(cat "$tmp/git.log")"
fi

sfy_home=$tmp/no-factory
sync_run "sync needs SFY_HOME to exist" 64 sync --config "$cfg"

exit $fail
