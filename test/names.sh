#!/bin/sh
# Runs bin/sfy-rex against test/fake/rex, which records its calls. Every call
# passes the flags that sfy builds from its template values. Checks where each
# agent's pane is, that a lead pane address reaches only that pane, how alive maps
# replies to exit codes, that escape refuses sfy and a session address, what
# capture, enter and panes do, that a call without the flags exits with 64, and
# how the script finds rex, including which.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-rex
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/empty" "$tmp/home" "$tmp/panes"
unset SFY_HOME

fail=0
# run DESCRIPTION EXPECTED-CALLS EXPECTED-RC SUBCOMMAND ARGS...
# It puts the flags of sfy for the factory of $SFY_HOME before the name.
run() {
  desc=$1 want=$2 wantrc=$3
  shift 3
  sub=$1
  shift
  case $sub in
  capture | enter | type) set -- "$sub" --prefix "$(prefix_of)" "$@" ;;
  panes) # Every name is a task, so the lead is not a name to give.
    p=$(prefix_of)
    set -- panes --prefix "$p" $(printf '%s\n' "$@" | grep -vx "${p}lead") ;;
  *) stash=
    [ "$1" != --stash ] || { stash=$1; shift; }
    name=$1; shift; set -- "$sub" $(flags_for "$name") $stash "$name" "$@" ;;
  esac
  : > "$tmp/calls"
  rc=0
  CALLS="$tmp/calls" HOME="$tmp/home" PATH="$here/fake:$PATH" PANES="$tmp/panes" \
    ONE_PANE="$here/fixtures/rex/block-ls-one-unlabelled.json" \
    sh "$script" "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
  got=$(cat "$tmp/calls")
  if [ "$got" = "$want" ] && [ "$rc" = "$wantrc" ]; then
    echo "ok   $desc"
  else
    echo "FAIL $desc: rc=$rc got '$got'"; fail=1
  fi
}

# expect_out DESCRIPTION WANT compares the stdout of the last run.
expect_out() {
  got=$(cat "$tmp/out")
  if [ "$got" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: got '$got'"; fail=1; fi
}

# prefix_of prints the prefix that sfy gives the factory of $SFY_HOME.
prefix_of() {
  base=${SFY_HOME##*/}
  [ "${SFY_HOME%/.sfy}" != "$SFY_HOME" ] || printf '%s-' "$base"
}

# flags_for NAME prints the flags that sfy passes for the agent NAME of $SFY_HOME.
flags_for() {
  case $1 in
  block:* | session:*) echo "--factory x --agent lead --kind lead"; return ;;
  esac
  p=$(prefix_of)
  a=${1#"$p"}
  case $a in
  lead | main) k=lead ;;
  sfy) k=process ;;
  review-*) k=reviewer ;;
  *) k=worker ;;
  esac
  f=${p%-}
  echo "--factory ${f:-default} --agent $a --kind $k"
}

esc=$(printf '\033')
pre="$esc[200~"
post="$esc[201~"

live=$(cat "$here/process-live.json")
dead=$(cat "$here/process-dead.json")
missing=$(cat "$here/process-missing.txt")
a=session:01a1e3e3-ebe3-7271-80b2-45819d15a708
b=block:02b2f4f4-fcf4-8382-91c3-56920e26b819

# --- A pane address
#
# sfy passes the lead as a session address, or as a pane address when whoami
# saw $REX_BLOCK. Send, alive and stop reach it with -s or -b, whatever pane
# the operator focuses. Start never gets an address. Nothing looks in leads.
export SFY_HOME="$tmp/factories/acme"
run "send $a" "send -s $a -- ${pre}hello${post}
send-key -s $a enter" 0 send $a hello
BLOCK_OUT=$live run "alive $a" "--autostart=false block call -s $a process" 0 alive $a
run "send $b" "send -b $b -- ${pre}hello${post}
send-key -b $b enter" 0 send $b hello
BLOCK_OUT=$live run "alive $b" "--autostart=false block call -b $b process" 0 alive $b
blockmissing=$(cat "$here/process-block-missing.txt")
BLOCK_OUT=$blockmissing BLOCK_RC=1 run "alive $b: pane closed" "--autostart=false block call -b $b process" 1 alive $b
# send wraps the text, and only the text, in bracketed paste markers. Enter
# follows the end marker. An end marker inside the text is removed, also one
# that the removal of another end marker would rebuild.
run "send a two-line text pastes it, then presses Enter" "send -b $b -- ${pre}one
two${post}
send-key -b $b enter" 0 send $b "one
two"
run "send strips an end marker from the text" "send -b $b -- ${pre}ab${post}
send-key -b $b enter" 0 send $b "a${post}b"
run "send strips a rebuilt end marker" "send -b $b -- ${pre}ab${post}
send-key -b $b enter" 0 send $b "a$esc[2${post}01~b"
run "send ignores --stash" "send -b $b -- ${pre}ab${post}
send-key -b $b enter" 0 send --stash $b ab
run "stop $b closes only the pane" "--autostart=false block close $b" 0 stop $b
run "escape $b" "--autostart=false send-key -b $b escape" 0 escape $b
run "escape $a is refused" "" 64 escape $a

# An old factory may still hold a session address. Stop kills that session
# only when it holds one pane, the lead's. A session with more panes may be the
# operator's own, so stop leaves it running and exits 1 with a message.
ls_call="--autostart=false block ls -s $a -q"
BLOCK_LS_OUT=block:01 run "stop $a: one pane" "$ls_call
--autostart=false kill $a" 0 stop $a
BLOCK_LS_OUT='block:01
block:02
block:03' run "stop $a: three panes" "$ls_call" 1 stop $a
BLOCK_LS_OUT='' run "stop $a: no pane" "$ls_call" 1 stop $a
BLOCK_LS_RC=1 BLOCK_LS_OUT=block:01 run "stop $a: block ls fails" "$ls_call" 1 stop $a
rc=0
err=$(CALLS="$tmp/calls" HOME="$tmp/home" PATH="$here/fake:$PATH" BLOCK_LS_OUT='block:01
block:02' sh "$script" stop --factory x --agent lead --kind lead $a 2>&1) || rc=$?
if [ "$rc" = 1 ] && [ "$err" = "sfy-rex stop: $a holds other panes, so stop leaves it running" ]; then
  echo "ok   stop $a: message for a shared session"; else
  echo "FAIL stop $a message: rc=$rc '$err'"; fail=1; fi

# --- The shared session tasks
#
# A task's pane is in tasks, in the window t<N>-<factory>, or t<N>-<factory>-<session>
# for a session other than worker. An agent with a round, other than a reviewer,
# adds -<round>. A task without a window there falls back to
# the window <factory>/<agent> of the last version, and then to its old window in
# <prefix>agents. send, escape and alive reach the pane by its block id alone.
id=block:00000000-0000-7000-8000-000000000001
w=t530-acme
look="--autostart=false block ls -s tasks -w $w --json"
mid="--autostart=false block ls -s tasks -w acme/worker-t530 --json"
mkdir -p "$tmp/panes/tasks/acme"
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/$w"
run "send $w uses its block" "$look
send -b $id -- ${pre}hello${post}
send-key -b $id enter" 0 send acme-worker-t530 hello
run "escape $w uses its block" "$look
--autostart=false send-key -b $id escape" 0 escape acme-worker-t530
call="$look
--autostart=false block call -b $id process"
BLOCK_OUT=$live run "alive $w uses its block" "$call" 0 alive acme-worker-t530

# Alive maps the saved rex replies to exit codes. A live window has both a
# null last_exit and a child. A dead window kept open has a last_exit object.
BLOCK_OUT=$dead run "alive: last_exit, no child" "$call" 1 alive acme-worker-t530
BLOCK_OUT=$missing BLOCK_RC=1 run "alive: window not found" "$call" 1 alive acme-worker-t530
BLOCK_OUT='{"child":null}' run "alive: null child" "$call" 1 alive acme-worker-t530
BLOCK_OUT='{"home":"/home/user"}' run "alive: unknown reply" "$call" 2 alive acme-worker-t530
BLOCK_OUT='' run "alive: empty reply" "$call" 2 alive acme-worker-t530
BLOCK_OUT='boom' BLOCK_RC=1 run "alive: rex error" "$call" 2 alive acme-worker-t530

# A worker that started before the tab names keeps its window <factory>/<agent>.
# One that started before tasks existed keeps its old window.
new9="--autostart=false block ls -s tasks -w t9-acme --json"
mid9="--autostart=false block ls -s tasks -w acme/worker-t9 --json"
old="$new9
$mid9"
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/acme/worker-t9"
run "send reaches the window of the last version" "$old
send -b $id -- ${pre}hello${post}
send-key -b $id enter" 0 send acme-worker-t9 hello
BLOCK_OUT=$live run "alive reaches the window of the last version" "$old
--autostart=false block call -b $id process" 0 alive acme-worker-t9
run "escape reaches the window of the last version" "$old
--autostart=false send-key -b $id escape" 0 escape acme-worker-t9
rm "$tmp/panes/tasks/acme/worker-t9"
run "send reaches the old window" "$old
send -s acme-agents -w acme-worker-t9 -- ${pre}hello${post}
send-key -s acme-agents -w acme-worker-t9 enter" 0 send acme-worker-t9 hello
BLOCK_OUT=$missing BLOCK_RC=1 run "alive with no window in any place" "$old
--autostart=false block call -s acme-agents -w acme-worker-t9 process" 1 alive acme-worker-t9

# lagom-trust and lagom-lead pass the plain agent name. capture, enter and type
# find the agent's window.
run "capture $w adds the session" "$look
--autostart=false capture -s tasks -b $id --unwrap --trim" 0 capture worker-t530
run "enter $w uses its block" "$look
--autostart=false send-key -b $id enter" 0 enter worker-t530
run "type $w uses its block" "$look
--autostart=false send -b $id -- hello" 0 type worker-t530 hello
run "capture worker-t9 uses the old window" "$old
--autostart=false capture -s acme-agents -w acme-worker-t9 --unwrap --trim" 0 capture worker-t9
run "enter worker-t9 uses the old window" "$old
--autostart=false send-key -s acme-agents -w acme-worker-t9 enter" 0 enter worker-t9
# Three unlabelled panes: the pane is not certain, so no key goes out.
mkdir -p "$tmp/panes/tasks/acme"
cp "$here/fixtures/rex/block-ls-three-unlabelled.json" "$tmp/panes/tasks/acme/worker-t3"
run "enter in three unlabelled panes sends no key" "--autostart=false block ls -s tasks -w t3-acme --json
--autostart=false block ls -s tasks -w acme/worker-t3 --json" 2 enter worker-t3

# panes reads tasks and the old agents session once each. The session's own
# label and the other windows of the real reply in the fixture are not printed.
WINDOW_LS_OUT='{"windows":[{"window_id":"window:1","label":"t530-acme"},{"window_id":"window:2","label":"acme-worker-t9"},{"window_id":"window:3","label":"acme/worker-t4"},{"window_id":"window:4","label":"t5-acme-review"},{"window_id":"window:5","label":"t6-acme-planner-1"}]}' \
  run "panes reads tasks and the old session" "--autostart=false window ls -s tasks --json
--autostart=false window ls -s acme-agents --json
--autostart=false window ls -s sfy-agents --json" 0 panes worker-t530 worker-t9 worker-t1 acme-lead worker-t4 review-t5-1 planner-t6-0 planner-t6-1
expect_out "panes prints the names with a window in any place" "worker-t530
worker-t9
worker-t4
review-t5-1
planner-t6-1"
ls_json=$(cat "$here/fixtures/trust/rex-window-ls.json")
WINDOW_LS_OUT=$ls_json run "panes with the real reply" "--autostart=false window ls -s tasks --json
--autostart=false window ls -s acme-agents --json" 0 \
  panes acme-worker-t445 acme-review-t9-1 acme-worker-t2
expect_out "panes prints the names of the real reply that have a window" acme-worker-t445
WINDOW_LS_OUT=$ls_json WINDOW_LS_RC=3 run "panes when the session is missing" \
  "--autostart=false window ls -s tasks --json
--autostart=false window ls -s acme-agents --json" 0 panes acme-worker-t445
expect_out "panes prints nothing when the listing fails" ""
run "panes without names" "--autostart=false window ls -s tasks --json" 0 panes
expect_out "panes without names prints nothing" ""

run "escape acme-sfy is refused" "" 64 escape acme-sfy

# start opens a task in tasks and labels its pane with the window name. It
# checks the window of the last version too.
rm -r "$tmp/panes/tasks"
WINDOW_LS_RC=1 run "start opens $w in a new tasks" "window ls -s tasks
new tasks --window idle -c /work/d -- tail -f /dev/null
$look
$mid
window new -s tasks $w -c /work/d --keep-open --focus=false -- echo hi
$look
block rename -s tasks $id $w" 0 start acme-worker-t530 /work/d echo hi

# A second start of a live window is refused, in either place. A dead one is
# closed first.
BLOCK_OUT=$live run "start refuses a live $w" "window ls -s tasks
$look
--autostart=false block call -b $id process" 1 start acme-worker-t530 /work/d echo hi
BLOCK_OUT=$dead run "start replaces a dead $w" "window ls -s tasks
$look
--autostart=false block call -b $id process
--autostart=false window close -s tasks $w
$mid
window new -s tasks $w -c /work/d --keep-open --focus=false -- echo hi
$look
block rename -s tasks $id $w" 0 start acme-worker-t530 /work/d echo hi
rm "$tmp/panes/tasks/$w"
mkdir -p "$tmp/panes/tasks/acme"
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/acme/worker-t530"
BLOCK_OUT=$live run "start refuses a live acme/worker-t530" "window ls -s tasks
$look
$mid
--autostart=false block call -b $id process" 1 start acme-worker-t530 /work/d echo hi
BLOCK_OUT=$dead run "start replaces a dead acme/worker-t530" "window ls -s tasks
$look
$mid
--autostart=false block call -b $id process
--autostart=false window close -s tasks acme/worker-t530
window new -s tasks $w -c /work/d --keep-open --focus=false -- echo hi
$look
block rename -s tasks $id $w" 0 start acme-worker-t530 /work/d echo hi

# The factory is part of the window name, so another factory's worker-t530
# gets its own window. A custom session name is a task too, and a reviewer
# of any round has one window per task.
SFY_HOME=$tmp/factories/lfy-app run "start t530-lfy-app beside $w" "window ls -s tasks
--autostart=false block ls -s tasks -w t530-lfy-app --json
--autostart=false block ls -s tasks -w lfy-app/worker-t530 --json
window new -s tasks t530-lfy-app -c /work/d --keep-open --focus=false -- echo hi
--autostart=false block ls -s tasks -w t530-lfy-app --json
block rename -s tasks $id t530-lfy-app" 0 start lfy-app-worker-t530 /work/d echo hi
run "start puts a custom session name in tasks" "window ls -s tasks
--autostart=false block ls -s tasks -w t3-acme-planner --json
--autostart=false block ls -s tasks -w acme/planner-t3 --json
window new -s tasks t3-acme-planner -c /work/d --keep-open --focus=false -- echo hi
--autostart=false block ls -s tasks -w t3-acme-planner --json
block rename -s tasks $id t3-acme-planner" 0 start acme-planner-t3 /work/d echo hi
run "start gives a reviewer the tab of its task" "window ls -s tasks
--autostart=false block ls -s tasks -w t757-acme-review --json
--autostart=false block ls -s tasks -w acme/review-t757-2 --json
window new -s tasks t757-acme-review -c /work/d --keep-open --focus=false -- echo hi
--autostart=false block ls -s tasks -w t757-acme-review --json
block rename -s tasks $id t757-acme-review" 0 start acme-review-t757-2 /work/d echo hi
# A name without -t<N> keeps its window <factory>/<agent>.
run "start keeps acme/planner for a name without a task" "window ls -s tasks
--autostart=false block ls -s tasks -w acme/planner --json
window new -s tasks acme/planner -c /work/d --keep-open --focus=false -- echo hi
--autostart=false block ls -s tasks -w acme/planner --json
block rename -s tasks $id acme/planner" 0 start acme-planner /work/d echo hi

# Only a reviewer's rounds share a tab. Round 1 of another agent takes neither
# the pane of round 0 nor a pane in the tab without a round.
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/t1-acme-planner-0"
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/t1-acme-planner"
round1="--autostart=false block ls -s tasks -w t1-acme-planner-1 --json"
BLOCK_OUT=$missing BLOCK_RC=1 run "alive planner-t1-1 takes no other pane of the task" "$round1
--autostart=false block ls -s tasks -w acme/planner-t1-1 --json
--autostart=false block call -s sfy-agents -w acme-planner-t1-1 process" 1 alive acme-planner-t1-1
BLOCK_OUT=$live run "start gives planner-t1-1 a tab of its own" "window ls -s tasks
$round1
--autostart=false block ls -s tasks -w acme/planner-t1-1 --json
window new -s tasks t1-acme-planner-1 -c /work/d --keep-open --focus=false -- echo hi
$round1
block rename -s tasks $id t1-acme-planner-1" 0 start acme-planner-t1-1 /work/d echo hi

# stop closes the window it found, and the windows of the later places. A
# task with no window in tasks gets the old stop. The sfy process keeps its own
# session, but stop never kills a shared session.
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/$w"
run "stop closes $w and the older windows" "$look
--autostart=false window close -s tasks $w
--autostart=false window close -s tasks acme/worker-t530
--autostart=false window close -s acme-agents acme-worker-t530" 0 stop acme-worker-t530
rm "$tmp/panes/tasks/$w"
run "stop closes acme/worker-t530 and the old window" "$look
$mid
--autostart=false window close -s tasks acme/worker-t530
--autostart=false window close -s acme-agents acme-worker-t530" 0 stop acme-worker-t530
run "stop closes the old window" "$old
--autostart=false window close -s acme-agents acme-worker-t9" 0 stop acme-worker-t9
run "stop acme-sfy" "--autostart=false block ls -s sfy -w acme --json
--autostart=false kill acme-sfy" 0 stop acme-sfy
SFY_HOME=$tmp/home/.sfy run "stop sfy in the default factory" "--autostart=false block ls -s sfy -w sfy --json" 1 stop sfy
if [ "$(cat "$tmp/err")" = "sfy-rex stop: sfy is a shared session, so stop leaves it running" ]; then
  echo "ok   stop sfy names the shared session"; else
  echo "FAIL stop sfy message: '$(cat "$tmp/err")'"; fail=1; fi

# The default factory's window factory is sfy.
mkdir -p "$tmp/panes/tasks/sfy"
cp "$here/fixtures/rex/block-ls-one-unlabelled.json" "$tmp/panes/tasks/t1-sfy"
export SFY_HOME="$tmp/home/.sfy"
BLOCK_OUT=$live run "alive worker-t1 in the default factory" "--autostart=false block ls -s tasks -w t1-sfy --json
--autostart=false block call -b $id process" 0 alive worker-t1

# --- The shared session sfy
#
# The sfy process is in sfy, in the window <factory>, with the label sfy. A
# process without a window there is in its old session <prefix>sfy. The
# default factory has no prefix, so its old session, sfy, is the shared
# session. Nothing may act on it.
export SFY_HOME="$tmp/factories/jacobjnilsson"
n=jacobjnilsson-sfy
look="--autostart=false block ls -s sfy -w jacobjnilsson --json"
rm -rf "$tmp/panes/sfy"
WINDOW_LS_RC=1 run "start $n opens jacobjnilsson in a new sfy" "window ls -s sfy
new sfy --window idle -c /work/d -- tail -f /dev/null
$look
window new -s sfy jacobjnilsson -c /work/d --keep-open --focus=false -- echo hi
$look
block rename -s sfy $id sfy" 0 start $n /work/d echo hi
BLOCK_OUT=$live run "alive $n reads its block" "$look
--autostart=false block call -b $id process" 0 alive $n
run "stop $n closes only its window" "$look
--autostart=false window close -s sfy jacobjnilsson" 0 stop $n
run "escape $n is refused" "" 64 escape $n
rm "$tmp/panes/sfy/jacobjnilsson"
BLOCK_OUT=$live run "alive $n reads its old session" "$look
--autostart=false block call -s $n process" 0 alive $n
run "stop $n kills its old session" "$look
--autostart=false kill $n" 0 stop $n

# The default factory has no window sfy in the session sfy. The fake rex says
# that the shared session has a live child, which belongs to another factory.
# Neither alive nor send may read or write it.
export SFY_HOME="$tmp/home/.sfy"
look="--autostart=false block ls -s sfy -w sfy --json"
BLOCK_OUT=$live run "alive sfy in the default factory" "$look" 1 alive sfy
run "send sfy in the default factory" "$look" 1 send sfy hello
run "escape sfy in the default factory is refused" "" 64 escape sfy

# --- The shared session leads
#
# A lead's pane is in leads, in the window <factory>, with the label
# <factory>, or the older labels "<factory> lead" and lead. The window may also hold the notes
# and status panes. A lead without a window there is in its old session, named
# as sfy names the lead.

# lead_cases NAME WINDOW runs each subcommand for the lead NAME of SFY_HOME.
lead_cases() {
  n=$1 w=$2
  look="--autostart=false block ls -s leads -w $w --json"
  rm -rf "$tmp/panes/leads"

  WINDOW_LS_RC=1 run "start $n opens $w in a new leads" "window ls -s leads
new leads --window idle -c /work/d -- tail -f /dev/null
$look
window new -s leads $w -c /work/d --keep-open --focus=false -- echo hi
$look
block rename -s leads $id $w" 0 start "$n" /work/d echo hi

  # The lead's pane is the second of three, so neither the first pane nor a
  # focused one can stand in for it.
  sed -e 's/"shell"/"sfy-status"/' -e "s/\"worker-t1\"/\"$w\"/" \
    "$here/fixtures/rex/block-ls-three-labelled.json" >"$tmp/panes/leads/$w"
  pane=${id%1}2
  run "send $n reaches the lead's pane" "$look
send -b $pane -- ${pre}hello${post}
send-key -b $pane enter" 0 send "$n" hello
  run "escape $n reaches the lead's pane" "$look
--autostart=false send-key -b $pane escape" 0 escape "$n"
  BLOCK_OUT=$live run "alive $n reads the lead's pane" "$look
--autostart=false block call -b $pane process" 0 alive "$n"
  run "stop $n closes only its window" "$look
--autostart=false window close -s leads $w" 0 stop "$n"

  # A lead from before the tab names carries the label "<factory> lead".
  sed -e 's/"shell"/"sfy-status"/' -e "s/\"worker-t1\"/\"$w lead\"/" \
    "$here/fixtures/rex/block-ls-three-labelled.json" >"$tmp/panes/leads/$w"
  run "send $n reaches a pane labelled $w lead" "$look
send -b $pane -- ${pre}hello${post}
send-key -b $pane enter" 0 send "$n" hello
  BLOCK_OUT=$live run "alive $n reads a pane labelled $w lead" "$look
--autostart=false block call -b $pane process" 0 alive "$n"

  # A lead from before the factory label carries the label lead.
  sed -e 's/"shell"/"sfy-status"/' -e 's/"worker-t1"/"lead"/' \
    "$here/fixtures/rex/block-ls-three-labelled.json" >"$tmp/panes/leads/$w"
  run "send $n reaches a pane labelled lead" "$look
send -b $pane -- ${pre}hello${post}
send-key -b $pane enter" 0 send "$n" hello
  run "escape $n reaches a pane labelled lead" "$look
--autostart=false send-key -b $pane escape" 0 escape "$n"
  BLOCK_OUT=$live run "alive $n reads a pane labelled lead" "$look
--autostart=false block call -b $pane process" 0 alive "$n"

  rm "$tmp/panes/leads/$w"
  run "send $n reaches its old session" "$look
send -s $n -- ${pre}hello${post}
send-key -s $n enter" 0 send "$n" hello
  run "escape $n reaches its old session" "$look
--autostart=false send-key -s $n escape" 0 escape "$n"
  BLOCK_OUT=$live run "alive $n reads its old session" "$look
--autostart=false block call -s $n process" 0 alive "$n"
  run "stop $n kills its old session" "$look
--autostart=false kill $n" 0 stop "$n"
}

export SFY_HOME="$tmp/factories/jacobjnilsson"
lead_cases jacobjnilsson-lead jacobjnilsson
lead_cases jacobjnilsson-main jacobjnilsson
export SFY_HOME="$tmp/home/.sfy"
lead_cases lead sfy
unset SFY_HOME

# --- Calls without the flags
#
# A call without the flags that sfy passes prints the usage and exits with 64.
# It calls no rex. whoami and which need no flags.
: > "$tmp/calls"
for args in "send acme-worker-t1 hello" "alive acme-worker-t1" "stop acme-worker-t1" \
  "escape acme-worker-t1" "start acme-worker-t1 /work/d echo hi" "show-main /h" \
  "capture acme-worker-t1" "enter acme-worker-t1" "panes acme-worker-t1"; do
  rc=0
  # shellcheck disable=SC2086
  CALLS="$tmp/calls" HOME="$tmp/home" PATH="$here/fake:$PATH" sh "$script" $args >/dev/null 2>&1 || rc=$?
  if [ "$rc" = 64 ] && [ ! -s "$tmp/calls" ]; then echo "ok   $args without flags exits 64"; else
    echo "FAIL $args without flags: rc=$rc calls='$(cat "$tmp/calls")'"; fail=1; fi
done

# whoami prints the pane when Rex sets $REX_BLOCK, else the session, else
# nothing. It needs no rex.
got=$(REX_BLOCK=block:42 REX_SESSION=session:42 PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" whoami)
if [ "$got" = block:42 ]; then echo "ok   whoami prints REX_BLOCK"; else echo "FAIL whoami with REX_BLOCK: '$got'"; fail=1; fi
got=$(unset REX_BLOCK; REX_SESSION=session:42 PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" whoami)
if [ "$got" = session:42 ]; then echo "ok   whoami without REX_BLOCK prints REX_SESSION"; else echo "FAIL whoami with REX_SESSION: '$got'"; fail=1; fi
got=$(unset REX_BLOCK REX_SESSION; PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" whoami)
if [ -z "$got" ]; then echo "ok   whoami without Rex prints nothing"; else echo "FAIL whoami without Rex: '$got'"; fail=1; fi

# Rex lookup: the PATH wins. Without it the script uses the Mac app bundle
# under $HOME. With neither it prints a clear error and exits 127.
mac="$tmp/home/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS"
mkdir -p "$mac"
printf '#!/bin/sh\necho mac >> "$CALLS"\n' > "$mac/rex"
chmod +x "$mac/rex"
: > "$tmp/calls"
CALLS="$tmp/calls" PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" stop --factory sfy --agent lead --kind lead lead 2>/dev/null || true
if [ "$(cat "$tmp/calls")" = mac ]; then echo "ok   rex falls back to the Mac app bundle"; else
  echo "FAIL Mac fallback: '$(cat "$tmp/calls")'"; fail=1; fi
# which prints the path that the lookup finds.
got=$(PATH="$here/fake" HOME="$tmp/home" /bin/sh "$script" which)
if [ "$got" = "$here/fake/rex" ]; then echo "ok   which prints the rex on the PATH"; else
  echo "FAIL which on PATH: '$got'"; fail=1; fi
got=$(PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" which)
if [ "$got" = "$mac/rex" ]; then echo "ok   which prints the Mac app bundle path"; else
  echo "FAIL which bundle: '$got'"; fail=1; fi
rm "$mac/rex"
rc=0
err=$(PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" which 2>&1) || rc=$?
if [ "$rc" = 127 ] && [ "$err" = "sfy-rex: rex not found; install it or add it to PATH" ]; then
  echo "ok   which without rex exits 127 with a clear message"; else
  echo "FAIL which without rex: rc=$rc '$err'"; fail=1; fi
rc=0
err=$(PATH="$tmp/empty" HOME="$tmp/home" /bin/sh "$script" stop --factory sfy --agent lead --kind lead lead 2>&1) || rc=$?
if [ "$rc" = 127 ] && [ "$err" = "sfy-rex: rex not found; install it or add it to PATH" ]; then
  echo "ok   missing rex exits 127 with a clear message"; else
  echo "FAIL missing rex: rc=$rc '$err'"; fail=1; fi
exit $fail
