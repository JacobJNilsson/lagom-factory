#!/bin/sh
# Tests bin/sfy-tmux against a fake tmux. The fake records each call, lists the
# sessions in $SESSIONS, prints a screen for a listed session and fails for any
# other. With NO_SERVER set, list-sessions fails the way it does without a server.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-tmux
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"

fail=0
ok() { echo "ok   $1"; }
bad() {
  echo "FAIL $1"
  fail=1
}

cat >"$tmp/bin/tmux" <<'STUB'
#!/bin/sh
echo "tmux $*" >>"$CALLS"
if [ "$1" = list-sessions ]; then
  [ -z "${NO_SERVER:-}" ] || exit 1
  cat "$SESSIONS"
  exit 0
fi
cmd=$1
case $cmd in
load-buffer) cat >/dev/null && exit 0 ;;
delete-buffer) exit 0 ;;
esac
t=
while [ $# -gt 0 ]; do [ "$1" = -t ] && t=$2; shift; done
t=${t#=}
t=${t%:}
grep -Fqx -- "$t" "$SESSIONS" || { echo "can't find session: $t" >&2; exit 1; }
[ "$cmd" != capture-pane ] || echo "screen of $t"
STUB
chmod +x "$tmp/bin/tmux"
printf 'lfy-app-worker-t1\nworker-t2\n' >"$tmp/sessions"

# check DESCRIPTION RC OUT CALLS ARGS...: run sfy-tmux with the fake and compare
# the exit code, stdout and recorded calls. A newline stands for itself in OUT
# and CALLS.
check() {
  desc=$1 wantrc=$2 wantout=$3 wantcalls=$4
  shift 4
  : >"$tmp/calls"
  rc=0
  out=$(CALLS="$tmp/calls" SESSIONS="$tmp/sessions" PATH="$tmp/bin:$PATH" sh "$script" "$@" 2>/dev/null) || rc=$?
  # A buffer name ends with a process id.
  calls=$(sed 's/lagom-paste-[0-9]*/lagom-paste-PID/g' "$tmp/calls")
  if [ "$rc" = "$wantrc" ] && [ "$out" = "$wantout" ] && [ "$calls" = "$wantcalls" ]; then
    ok "$desc"
  else
    bad "$desc: rc=$rc out '$out' calls '$calls'"
  fi
}

cap='tmux capture-pane -p -J -t =lfy-app-worker-t1:'
check "capture adds the prefix" 0 "screen of lfy-app-worker-t1" "$cap" capture --prefix lfy-app- worker-t1
check "capture keeps a name with the prefix" 0 "screen of lfy-app-worker-t1" "$cap" capture --prefix lfy-app- lfy-app-worker-t1
check "capture with an empty prefix names the bare session" 0 "screen of worker-t2" "tmux capture-pane -p -J -t =worker-t2:" capture --prefix "" worker-t2
check "capture of a missing session fails" 1 "" "tmux capture-pane -p -J -t =lfy-app-worker-t9:" capture --prefix lfy-app- worker-t9
check "capture --prefix --lines asks tmux for the scrollback" 0 "screen of lfy-app-worker-t1" "$cap -S -30" capture --prefix lfy-app- --lines 30 worker-t1
check "enter presses Enter in the session" 0 "" "tmux send-keys -t =lfy-app-worker-t1: Enter" enter --prefix lfy-app- worker-t1
check "enter in a missing session fails" 1 "" "tmux send-keys -t =lfy-app-worker-t9: Enter" enter --prefix lfy-app- worker-t9
check "keys presses keys in the session" 0 "" "tmux send-keys -t =lfy-app-worker-t1: Down" keys --prefix lfy-app- worker-t1 down
check "panes prints the names that have a session" 0 "worker-t1" "tmux list-sessions -F #{session_name}" panes --prefix lfy-app- worker-t1 worker-t3
check "panes with an empty prefix" 0 "worker-t2" "tmux list-sessions -F #{session_name}" panes --prefix "" worker-t1 worker-t2
NO_SERVER=1
export NO_SERVER
check "panes with no server prints nothing" 0 "" "tmux list-sessions -F #{session_name}" panes --prefix lfy-app- worker-t1
unset NO_SERVER

check "capture --name reads the session itself" 0 "screen of worker-t2" "tmux capture-pane -p -J -t =worker-t2:" capture --name worker-t2
check "capture --lines asks tmux for the scrollback" 0 "screen of worker-t2" "tmux capture-pane -p -J -t =worker-t2: -S -30" capture --name worker-t2 --lines 30
check "capture --lines rejects a word" 64 "" "" capture --name worker-t2 --lines many
check "keys maps each Rex key to its tmux name" 0 "" "tmux send-keys -t =worker-t2: Enter Escape Tab BTab Up Down Left Right BSpace PPage NPage C-c" keys --name worker-t2 enter escape tab shift+tab up down left right backspace pageup pagedown ctrl+c
check "keys with an unknown key sends nothing" 64 "" "" keys --name worker-t2 enter f5
check "keys without a key calls no tmux" 64 "" "" keys --name worker-t2
check "type sends the text literally with no Enter" 0 "" "tmux send-keys -t =worker-t2: -l -- two words" type --name worker-t2 "two words"
check "type in a missing session fails" 1 "" "tmux send-keys -t =worker-t9: -l -- hi" type --name worker-t9 hi
check "a failed paste deletes its buffer" 1 "" "tmux load-buffer -b lagom-paste-PID -
tmux paste-buffer -p -r -d -b lagom-paste-PID -t =worker-t9:
tmux delete-buffer -b lagom-paste-PID" paste --name worker-t9 hi
check "a --name command with an unknown name calls no tmux" 64 "" "" panes --name worker-t2 x

check "capture without --prefix calls no tmux" 64 "" "" capture worker-t1
check "enter without --prefix calls no tmux" 64 "" "" enter worker-t1
check "panes without --prefix calls no tmux" 64 "" "" panes worker-t1
check "capture without a name calls no tmux" 64 "" "" capture --prefix lfy-app-
check "an unknown command calls no tmux" 64 "" "" stop --prefix lfy-app- worker-t1
check "no arguments" 64 "" ""

exit $fail
