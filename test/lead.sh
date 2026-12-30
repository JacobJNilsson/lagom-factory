#!/bin/sh
# Tests bin/lagom-lead against the real sfy-rex and sfy-tmux with a fake rex, a
# fake tmux and a fake sfy that prints a fixed sfy config --json. The factory
# folder is named app, so the lead without an address is the window app of leads.
# The fake tmux records each call and the text that load-buffer reads.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/lagom-lead
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/app/sessions/lead" "$tmp/panes/leads"
cat >"$tmp/panes/leads/app" <<'JSON'
{"blocks":[{"block_id":"block:aaaa","label":"app","placement":"placed"}]}
JSON
cat >"$tmp/bin/sfy" <<'SFY'
#!/bin/sh
echo '{"version":1,"factory":{"session_prefix":"app-"},"settings":{"multiplexer":{"value":"rex","source":"default"}}}'
SFY
cat >"$tmp/bin/tmux" <<'TMUX_FAKE'
#!/bin/sh
echo "tmux $*" >>"$CALLS"
[ "$1" != load-buffer ] || { cat && echo; } >>"$CALLS"
TMUX_FAKE
chmod +x "$tmp/bin/sfy" "$tmp/bin/tmux"

fail=0

# check DESCRIPTION WANT-RC WANT-CALLS ARGS...: run lagom-lead and compare the
# exit code and the recorded rex calls. With NO_HOME set, SFY_HOME is unset.
check() {
  desc=$1 wantrc=$2 wantcalls=$3
  shift 3
  : >"$tmp/calls"
  rc=0
  if [ -n "${NO_HOME:-}" ]; then
    env -u SFY_HOME PATH="$tmp/bin:$here/fake:$PATH" CALLS="$tmp/calls" PANES="$tmp/panes" \
      sh "$script" "$@" >/dev/null 2>&1 || rc=$?
  else
    SFY_HOME="$tmp/app" PATH="$tmp/bin:$here/fake:$PATH" CALLS="$tmp/calls" PANES="$tmp/panes" \
      CAPTURE_OUT="one" sh "$script" "$@" >/dev/null 2>&1 || rc=$?
  fi
  # A tmux buffer name ends with a process id.
  calls=$(sed 's/lagom-paste-[0-9]*/lagom-paste-PID/g' "$tmp/calls")
  if [ "$rc" = "$wantrc" ] && [ "$calls" = "$wantcalls" ]; then
    echo "ok   $desc"
  else
    echo "FAIL $desc: rc=$rc calls '$calls'"
    fail=1
  fi
}

ls_call='--autostart=false block ls -s leads -w app --json'
check "capture without an address uses <prefix>lead" 0 "$ls_call
--autostart=false capture -s leads -b block:aaaa --unwrap --trim" capture --lines 30

echo 'block:xyz' >"$tmp/app/sessions/lead/address"
check "capture with an address uses it" 0 "--autostart=false capture -b block:xyz --unwrap --trim" capture
check "keys reaches the adapter as two keys" 0 "--autostart=false send-key -b block:xyz enter escape" keys enter escape
check "type reaches the adapter with the text" 0 "--autostart=false send -b block:xyz -- hello world" type "hello world"

check "keys refuses a key outside the list" 64 "" keys F13
check "keys refuses 17 keys" 64 "" keys up up up up up up up up up up up up up up up up up
check "capture refuses 2001 lines" 64 "" capture --lines 2001
check "type refuses a newline" 64 "" type "a
b"
check "type refuses ESC" 64 "" type "$(printf 'a\033b')"
check "type refuses an empty text" 64 "" type ""
long=$(awk 'BEGIN { for (i = 0; i < 4097; i++) printf "a" }')
check "type refuses 4097 bytes" 64 "" type "$long"
check "type takes 4096 bytes" 0 "--autostart=false send -b block:xyz -- ${long%a}" type "${long%a}"

esc=$(printf '\033')
lines=$(printf 'one\n\ttwo\nthree')
check "paste gives Rex the lines between paste markers, with no Enter" 0 \
  "--autostart=false send -b block:xyz -- ${esc}[200~$lines${esc}[201~" paste "$lines"
check "paste gives tmux the lines as one bracketed paste, with no Enter" 0 \
  "tmux load-buffer -b lagom-paste-PID -
$lines
tmux paste-buffer -p -r -d -b lagom-paste-PID -t =block:xyz:" paste --multiplexer tmux "$lines"
check "paste refuses ESC" 64 "" paste "$(printf 'a\033b')"
check "paste refuses a carriage return" 64 "" paste "$(printf 'a\rb')"
check "paste refuses an empty text" 64 "" paste ""
check "paste refuses 4097 bytes" 64 "" paste "$long"

# An agent's pane. status.json lists the agents of task t3.
cat >"$tmp/app/status.json" <<'JSON'
{"version":1,"tasks":[{"id":"t3","agents":["worker-t3","review-t3-1"]}]}
JSON
mkdir "$tmp/panes/tasks"
echo '{"blocks":[{"block_id":"block:bbbb","label":"t3-app","placement":"placed"}]}' >"$tmp/panes/tasks/t3-app"
echo '{"blocks":[{"block_id":"block:cccc","label":"t3-app-review","placement":"placed"}]}' >"$tmp/panes/tasks/t3-app-review"
# A test run by an agent inherits SFY_AGENT.
unset SFY_AGENT

check "keys --agent presses Enter in the reviewer's window" 0 "--autostart=false block ls -s tasks -w t3-app-review --json
--autostart=false send-key -b block:cccc enter" keys --agent review-t3-1 enter
check "type --agent types into the tmux session of the agent" 0 "tmux send-keys -t =app-worker-t3: -l -- hello" \
  type --agent worker-t3 --multiplexer tmux hello
check "an agent that no task lists exits 2" 2 "" keys --agent worker-t9 enter

export SFY_AGENT=worker-t1
check "capture --agent reads the worker's window, also for an agent" 0 "--autostart=false block ls -s tasks -w t3-app --json
--autostart=false capture -s tasks -b block:bbbb --unwrap --trim" capture --agent worker-t3 --lines 30
check "keys --agent refuses an agent" 1 "" keys --agent worker-t3 enter
check "type --agent refuses an agent" 1 "" type --agent worker-t3 hello
check "paste --agent refuses an agent" 1 "" paste --agent worker-t3 hello
unset SFY_AGENT

NO_HOME=1
check "a missing SFY_HOME exits 64" 64 "" capture

exit $fail
