#!/bin/sh
# Tests how bin/sfy-rex reaches the lead's pane with capture, keys, type and
# paste. The fake rex records each call. The lead app-lead has its window app in leads, and
# the pane block:aaaa.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-rex
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/panes/leads"
cat >"$tmp/panes/leads/app" <<'JSON'
{"blocks":[{"block_id":"block:aaaa","label":"app","placement":"placed"}]}
JSON

fail=0
flags="--factory app --agent lead --kind lead"
ls_call='--autostart=false block ls -s leads -w app --json'

# check DESCRIPTION WANT-RC WANT-OUT WANT-CALLS ARGS...: run sfy-rex with the
# fake and compare the exit code, stdout and the recorded calls. The fake
# captures the three lines one, two and three.
check() {
  desc=$1 wantrc=$2 wantout=$3 wantcalls=$4
  shift 4
  : >"$tmp/calls"
  rc=0
  out=$(PATH="$here/fake:$PATH" CALLS="$tmp/calls" PANES="$tmp/panes" CAPTURE_OUT="one
two
three" sh "$script" "$@" 2>/dev/null) || rc=$?
  calls=$(cat "$tmp/calls")
  if [ "$rc" = "$wantrc" ] && [ "$out" = "$wantout" ] && [ "$calls" = "$wantcalls" ]; then
    echo "ok   $desc"
  else
    echo "FAIL $desc: rc=$rc out '$out' calls '$calls'"
    fail=1
  fi
}

three="one
two
three"
two="two
three"

# shellcheck disable=SC2086
{
check "capture of a block address scopes to the block alone" 0 "$three" \
  "--autostart=false capture -b block:xyz --unwrap --trim" capture $flags block:xyz
check "capture of the lead finds its pane in leads" 0 "$three" \
  "$ls_call
--autostart=false capture -s leads -b block:aaaa --unwrap --trim" capture $flags app-lead
check "capture --lines keeps the last lines" 0 "$two" \
  "--autostart=false capture -b block:xyz --unwrap --trim" capture --lines 2 $flags block:xyz
check "capture --lines 0 is a usage error" 64 "" "" capture --lines 0 $flags block:xyz
check "capture of the sfy process is refused" 64 "" "" capture --factory app --agent sfy --kind process app-sfy
check "capture of a session address is refused" 64 "" "" capture $flags session:xyz
check "keys sends every key in one call" 0 "" \
  "--autostart=false send-key -b block:xyz up shift+tab enter" keys $flags block:xyz up shift+tab enter
check "keys of the lead finds its pane in leads" 0 "" \
  "$ls_call
--autostart=false send-key -b block:aaaa ctrl+c" keys $flags app-lead ctrl+c
check "keys with an unknown key calls no rex" 64 "" "" keys $flags block:xyz enter f5
check "keys of the sfy process is refused" 64 "" "" keys --factory app --agent sfy --kind process app-sfy enter
check "keys of a session address is refused" 64 "" "" keys $flags session:xyz enter
check "type sends the text with no Enter" 0 "" \
  "--autostart=false send -b block:xyz -- two words" type $flags block:xyz "two words"
check "type of the sfy process is refused" 64 "" "" type --factory app --agent sfy --kind process app-sfy hi
check "type of a session address is refused" 64 "" "" type $flags session:xyz hi
check "paste of the sfy process is refused" 64 "" "" paste --factory app --agent sfy --kind process app-sfy hi
check "paste of a session address is refused" 64 "" "" paste $flags session:xyz hi
}

# A caller in a Rex pane of another session reaches the lead's pane all the same.
export REX_SESSION=session:other REX_BLOCK=block:other
export BLOCK_OUT='{"child":{}}'
esc=$(printf '\033')
pasted="${esc}[200~hi${esc}[201~"
# shellcheck disable=SC2086
{
check "alive from another session" 0 "" \
  "$ls_call
--autostart=false block call -b block:aaaa process" alive $flags app-lead
check "send from another session" 0 "" \
  "$ls_call
send -b block:aaaa -- $pasted
send-key -b block:aaaa enter" send $flags app-lead hi
check "keys from another session" 0 "" \
  "$ls_call
--autostart=false send-key -b block:aaaa enter" keys $flags app-lead enter
check "type from another session" 0 "" \
  "$ls_call
--autostart=false send -b block:aaaa -- hi" type $flags app-lead hi
check "paste from another session" 0 "" \
  "$ls_call
--autostart=false send -b block:aaaa -- $pasted" paste $flags app-lead hi
check "capture from another session" 0 "$three" \
  "$ls_call
--autostart=false capture -s leads -b block:aaaa --unwrap --trim" capture $flags app-lead
check "stop of a block address from another session" 0 "" \
  "--autostart=false block close block:xyz" stop $flags block:xyz
}

exit $fail
