#!/bin/sh
# Tests bin/lagom-trust. The detector runs on the screens in
# test/fixtures/trust. pending and accept run against a fake rex and a fake
# tmux that print a screen per agent and record their calls. sync and add run
# against a scratch config file in a temporary folder, never the real one.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/lagom-trust
screens=$here/fixtures/trust
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/screen" "$tmp/home"

fail=0
ok() { echo "ok   $1"; }
bad() {
  echo "FAIL $1"
  fail=1
}

# The fakes print $SCREENS/<agent> for a capture and record every call. rex
# names the agent with -w, tmux with -t =<agent>:. Each file in $SCREENS is a
# pane that the listing shows. A file in $SCREENS/tasks is a pane in the window
# sfy/<agent> of tasks, which rex names with -b block:<agent>. With LIST_FAIL
# set, the listing fails the way it does when the Rex session or the tmux
# server does not exist.
#
# rex window ls --json prints the sample in rex-window-ls.json from a real
# Rex, with the session's label and one window per screen file of that
# session added. The sample's own windows are a shell and an agent of another
# factory, so pending must capture neither.
cat >"$tmp/bin/rex" <<'STUB'
#!/bin/sh
echo "rex $*" >>"$CALLS"
s= w= b=
for a; do
  case $prev in -s) s=$a ;; -w) w=$a ;; -b) b=$a ;; esac
  prev=$a
done
case " $* " in
*" window ls "*" --json "*)
  [ -z "${LIST_FAIL:-}" ] || { echo "Error: session target \"$s\" not found" >&2; exit 3; }
  set --
  for f in "$SCREENS"/*; do
    [ -f "$f" ] || continue
    n=${f##*/}
    # The session rule of bin/sfy-rex.
    p=${n%%worker-*}
    [ "$p" != "$n" ] || p=${n%%review-*}
    [ "$p" != "$n" ] || p=
    [ "${p:-sfy-}agents" != "$s" ] || set -- "$@" "$n"
  done
  if [ "$s" = tasks ]; then
    for f in "$SCREENS"/tasks/*; do
      [ -f "$f" ] && set -- "$@" "sfy/${f##*/}"
    done
  fi
  exec jq --arg s "$s" '.label = $s | .windows += ($ARGS.positional | map({window_id: ("window:" + .), label: .}))' \
    --args "$@" <"$REX_LS"
  ;;
*" block ls "*)
  a=${w#sfy/}
  [ -f "$SCREENS/tasks/$a" ] || { echo "Error: window target \"$w\" not found" >&2; exit 3; }
  echo "{\"blocks\":[{\"block_id\":\"block:$a\",\"label\":\"$a\"}]}"
  exit 0
  ;;
esac
f=$SCREENS/$w
[ -z "$b" ] || f=$SCREENS/tasks/${b#block:}
cat "$f" 2>/dev/null || { echo "not found" >&2; exit 1; }
STUB
cat >"$tmp/bin/tmux" <<'STUB'
#!/bin/sh
echo "tmux $*" >>"$CALLS"
if [ "$1" = list-sessions ]; then
  [ -z "${LIST_FAIL:-}" ] || { echo "no server running on /tmp/tmux-1000/default" >&2; exit 1; }
  ls "$SCREENS"
  exit 0
fi
t=
while [ $# -gt 0 ]; do [ "$1" = -t ] && t=$2; shift; done
t=${t#=}
t=${t%:}
cat "$SCREENS/$t" 2>/dev/null || { echo "can't find session: $t" >&2; exit 1; }
STUB
# sfy config --json prints $tmp/sfy-config, which stays empty unless a test
# fills it. It exits 1 when SFY_CONFIG_FAIL is set.
cat >"$tmp/bin/sfy" <<'STUB'
#!/bin/sh
echo "sfy $*" >>"${SFY_CALLS:-/dev/null}"
[ -z "${SFY_CONFIG_FAIL:-}" ] || exit 1
[ "$1" = config ] && cat "$SFY_CONFIG_OUT" 2>/dev/null
exit 0
STUB
chmod +x "$tmp/bin/rex" "$tmp/bin/tmux" "$tmp/bin/sfy"
SFY_CONFIG_OUT=$tmp/sfy-config
REX_LS=$screens/rex-window-ls.json
export SFY_CONFIG_OUT REX_LS
# config_json MULTIPLEXER PREFIX writes the sfy config --json document. A rex
# call needs the prefix from it, so it starts with rex and no prefix.
config_json() {
  jq -n --arg m "$1" --arg p "$2" '{version: 1, factory: {session_prefix: $p}, settings: {max_workers: {value: 4, source: "default"}, multiplexer: {value: $m, source: "default"}}}' >"$SFY_CONFIG_OUT"
}
config_json rex ""

# run DESCRIPTION EXPECTED-RC EXPECTED-CALLS ARGS...: run the script with the
# fakes and check the exit code and the recorded calls. Stdout goes to
# $tmp/out.
run() {
  desc=$1 wantrc=$2 want=$3
  shift 3
  : >"$tmp/calls"
  rc=0
  CALLS="$tmp/calls" SCREENS="$tmp/screen" SFY_HOME="$sfy_home" HOME="$tmp/home" \
    PATH="$tmp/bin:$PATH" sh "$script" "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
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

# Each call to sfy-rex target looks for the agent's window in tasks first.
look() { echo "rex --autostart=false block ls -s tasks -w sfy/$1 --json"; }
cap() {
  look "$1"
  echo "rex --autostart=false capture -s sfy-agents -w $1 --unwrap --trim"
}
enter() {
  look "$1"
  echo "rex --autostart=false send-key -s sfy-agents -w $1 enter"
}
# pending lists the windows once, then captures each agent that has one. The
# main window is listed but never captured.
list_call="rex --autostart=false window ls -s tasks --json
rex --autostart=false window ls -s sfy-agents --json"
all_caps="$list_call
$(cap review-t2-1)
$(cap worker-t1)
$(cap worker-t3)"

run "pending lists the agents with a dialog" 0 "$all_caps" pending
expect_out "pending text output" "review-t2-1	/home/user/src/other repo
worker-t1	/home/user/src/example-repo"
run "pending --json" 0 "$all_caps" pending --json
expect_out "pending JSON output" '[{"agent":"review-t2-1","folder":"/home/user/src/other repo"},{"agent":"worker-t1","folder":"/home/user/src/example-repo"}]'

cp "$screens/prompt.txt" "$tmp/screen/worker-t1"
cp "$screens/prompt.txt" "$tmp/screen/review-t2-1"
run "pending with no dialog" 0 "$all_caps" pending --json
expect_out "pending JSON with no dialog" '[]'
run "pending text with no dialog" 0 "$all_caps" pending
expect_out "pending text with no dialog prints nothing" ""
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
cp "$screens/dialog-old.txt" "$tmp/screen/review-t2-1"

# Agents of tasks without a window outnumber the windows. Only a listed
# window costs a capture.
status worker-t1 review-t2-1 worker-t3 $(seq -f 'worker-t%g' 100 149)
run "pending captures no agent without a pane" 0 "$all_caps" pending --json
expect_out "pending JSON with ended agents" '[{"agent":"review-t2-1","folder":"/home/user/src/other repo"},{"agent":"worker-t1","folder":"/home/user/src/example-repo"}]'
status worker-t1 review-t2-1 worker-t3

LIST_FAIL=1
export LIST_FAIL
run "pending lists nothing when the listing fails" 0 "$list_call" pending --json
expect_out "pending JSON when the listing fails" '[]'
run "pending with tmux and no server" 0 "tmux list-sessions -F #{session_name}" pending --json --multiplexer tmux
expect_out "pending JSON with no tmux server" '[]'
unset LIST_FAIL
cp "$screens/prompt.txt" "$tmp/screen/review-t2-1"

run "accept sends one enter" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
run "accept refused when the folder differs" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/other-repo
cp "$screens/prompt.txt" "$tmp/screen/worker-t1"
run "accept refused when the dialog is gone" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/example-repo
cp "$screens/dialog-cursor-no.txt" "$tmp/screen/worker-t1"
run "accept refused with the cursor on No" 1 "$(cap worker-t1)" accept worker-t1 /home/user/src/example-repo
run "accept refused for an unknown agent" 2 "" accept worker-t99 /home/user/src/example-repo
run "accept refused for the main agent" 2 "" accept main /home/user/src/example-repo
rm "$tmp/screen/worker-t1"
run "accept fails when the pane is missing" 3 "$(cap worker-t1)" accept worker-t1 /home/user/src/example-repo
run "accept needs two arguments" 64 "" accept worker-t1
run "accept refused for an archived task" 2 "" accept worker-t4 /home/user/src/example-repo

# A missing status.json, or one with another version, lists no agent.
mv "$sfy_home/status.json" "$tmp/status.json"
run "pending with no status.json" 0 "rex --autostart=false window ls -s tasks --json" pending --json
expect_out "pending JSON with no status.json" '[]'
if [ "$(cat "$tmp/err")" = "lagom-trust: no agents, $sfy_home/status.json is missing or has another version" ]; then ok "a missing status.json gives one line on stderr"; else bad "stderr: $(cat "$tmp/err")"; fi
run "accept with no status.json" 2 "" accept worker-t1 /home/user/src/example-repo
printf '{"version":2,"tasks":[{"id":"t1","agents":["worker-t1"]}]}\n' >"$sfy_home/status.json"
run "accept with another status.json version" 2 "" accept worker-t1 /home/user/src/example-repo
mv "$tmp/status.json" "$sfy_home/status.json"

# A state folder prefix picks the Rex session the way bin/sfy-rex does.
status worker-t1 work-worker-t5
cp "$screens/dialog.txt" "$tmp/screen/work-worker-t5"
run "accept finds a prefixed window in <prefix>agents" 0 "$(look work-worker-t5)
rex --autostart=false capture -s work-agents -w work-worker-t5 --unwrap --trim
$(look work-worker-t5)
rex --autostart=false send-key -s work-agents -w work-worker-t5 enter" accept work-worker-t5 /home/user/src/example-repo
status worker-t1 review-t2-1 worker-t3

# tmux, picked by flag and by the multiplexer line of sfy config.
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
run "tmux accept by flag" 0 "tmux capture-pane -p -J -t =worker-t1:
tmux send-keys -t =worker-t1: Enter" accept worker-t1 /home/user/src/example-repo --multiplexer tmux
config_json tmux ""
run "tmux pending from sfy config" 0 "tmux list-sessions -F #{session_name}
tmux capture-pane -p -J -t =review-t2-1:
tmux capture-pane -p -J -t =worker-t1:
tmux capture-pane -p -J -t =worker-t3:" pending --json
expect_out "tmux pending JSON" '[{"agent":"worker-t1","folder":"/home/user/src/example-repo"}]'
cp "$screens/prompt.txt" "$tmp/screen/worker-t1"
run "tmux accept refused when the dialog is gone" 1 "tmux capture-pane -p -J -t =worker-t1:" accept worker-t1 /home/user/src/example-repo

# A factory with a prefix names its tmux sessions <prefix><agent>. The session
# of the default factory, worker-t1, is another factory's pane.
config_json tmux lfy-app-
status worker-t1
cp "$screens/dialog.txt" "$tmp/screen/lfy-app-worker-t1"
run "tmux pending finds the prefixed session" 0 "tmux list-sessions -F #{session_name}
tmux capture-pane -p -J -t =lfy-app-worker-t1:" pending
expect_out "tmux pending prints the agent without the prefix" "worker-t1	/home/user/src/example-repo"
run "tmux accept presses Enter in the prefixed session" 0 "tmux capture-pane -p -J -t =lfy-app-worker-t1:
tmux send-keys -t =lfy-app-worker-t1: Enter" accept worker-t1 /home/user/src/example-repo
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
run "tmux accept never names the session of the default factory" 0 "tmux capture-pane -p -J -t =lfy-app-worker-t1:
tmux send-keys -t =lfy-app-worker-t1: Enter" accept worker-t1 /home/user/src/example-repo
SFY_CONFIG_FAIL=1
export SFY_CONFIG_FAIL
run "tmux accept without a known prefix calls no tmux" 3 "" accept worker-t1 /home/user/src/example-repo --multiplexer tmux
unset SFY_CONFIG_FAIL
rm "$tmp/screen/lfy-app-worker-t1"
status worker-t1 review-t2-1 worker-t3
config_json "" ""
# A config.toml in the factory folder no longer decides. sfy config does.
printf 'multiplexer = "tmux"\n' >"$sfy_home/config.toml"
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
run "rex stays the default without a multiplexer" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
rm "$sfy_home/config.toml"
config_json rex ""
run "rex from sfy config" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
SFY_CONFIG_FAIL=1
export SFY_CONFIG_FAIL
run "a failed sfy config stops rex with the pane error" 3 "" accept worker-t1 /home/user/src/example-repo
if [ "$(cat "$tmp/err")" = "lagom-trust: cannot capture the pane of worker-t1" ]; then ok "the pane error names the agent"; else bad "pane error: $(cat "$tmp/err")"; fi
unset SFY_CONFIG_FAIL
# A prefixed factory passes its prefix to sfy-rex, so the window is in work-agents.
config_json rex work-
status worker-t1 work-worker-t5
cp "$screens/dialog.txt" "$tmp/screen/work-worker-t5"
run "accept passes the prefix of sfy config" 0 "rex --autostart=false block ls -s tasks -w work/worker-t5 --json
rex --autostart=false capture -s work-agents -w work-worker-t5 --unwrap --trim
rex --autostart=false block ls -s tasks -w work/worker-t5 --json
rex --autostart=false send-key -s work-agents -w work-worker-t5 enter" accept work-worker-t5 /home/user/src/example-repo
config_json rex ""

# A worker in the shared session tasks is found by its window sfy/<agent> and
# reached by its block id, both by pending and by accept.
status worker-t1 worker-t3 worker-t7
mkdir "$tmp/screen/tasks"
cp "$screens/dialog.txt" "$tmp/screen/tasks/worker-t7"
run "pending finds a worker in tasks" 0 "$list_call
$(cap worker-t1)
$(cap worker-t3)
$(look worker-t7)
rex --autostart=false capture -s tasks -b block:worker-t7 --unwrap --trim" pending --json
expect_out "pending JSON with a worker in tasks" '[{"agent":"worker-t1","folder":"/home/user/src/example-repo"},{"agent":"worker-t7","folder":"/home/user/src/example-repo"}]'
run "accept reaches a worker in tasks by its block" 0 "$(look worker-t7)
rex --autostart=false capture -s tasks -b block:worker-t7 --unwrap --trim
$(look worker-t7)
rex --autostart=false send-key -b block:worker-t7 enter" accept worker-t7 /home/user/src/example-repo
rm -r "$tmp/screen/tasks"

# A link in another folder, as install.sh makes, finds both adapters in the
# folder of the real script.
mkdir "$tmp/linked"
ln -s "$script" "$tmp/linked/lagom-trust"
script=$tmp/linked/lagom-trust
status worker-t1
cp "$screens/dialog.txt" "$tmp/screen/worker-t1"
run "a linked lagom-trust finds sfy-rex" 0 "$(cap worker-t1)
$(enter worker-t1)" accept worker-t1 /home/user/src/example-repo
config_json tmux ""
run "a linked lagom-trust finds sfy-tmux" 0 "tmux capture-pane -p -J -t =worker-t1:
tmux send-keys -t =worker-t1: Enter" accept worker-t1 /home/user/src/example-repo
config_json rex ""
script=$here/../bin/lagom-trust
status worker-t1 review-t2-1 worker-t3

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
