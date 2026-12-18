#!/bin/sh
# Runs bin/sfy-rex show-main against test/fake/rex. The fake answers block ls
# with a saved reply. test/block-ls.json is a reply from
# rex block ls -s sfy-main --json (rex 0.1.0 beta) with the ids replaced. It
# holds the labels shell, sfy-notes and sfy-status, the old names of the panes. The script only looks for
# the label strings.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-rex
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The same reply without the two panes: only its first block.
cat > "$tmp/no-panes.json" <<'JSON'
{
  "blocks": [
    {
      "block_id": "block:00000000-0000-7000-8000-000000000001",
      "label": "shell",
      "creator_name": "com.superlogical.terminal",
      "flavor": "com.superlogical.terminal.shell",
      "placement": "placed"
    }
  ]
}
JSON

# A block labelled shell whose creator_name holds the text sfy-status. It is no
# status pane.
sed 's/com.superlogical.terminal"/sfy-status"/' "$tmp/no-panes.json" > "$tmp/lookalike.json"
panes=$here/block-ls.json
nopanes=$tmp/no-panes.json
lookalike=$tmp/lookalike.json

# Two lead windows in leads. Window app holds only its lead's pane. Window web
# also holds both labels, so its panes must not hide app's.
mkdir -p "$tmp/panes/leads"
cat > "$tmp/panes/leads/app" <<'JSON'
{"blocks":[{"block_id":"block:aaaa","label":"lead","placement":"placed"}]}
JSON
cat > "$tmp/panes/leads/web" <<'JSON'
{"blocks":[{"block_id":"block:bbbb","label":"lead"},{"block_id":"block:cccc","label":"sfy-notes"},{"block_id":"block:dddd","label":"sfy-status"}]}
JSON

fail=0
# The flags that sfy passes for a lead. The agent is lead, so a name such as
# app-lead has the prefix app-.
flags="--factory app --agent lead --kind lead"
# check DESCRIPTION EXPECTED-CALLS JSON [ENV=VALUE...]
# EXPECTED-CALLS lists every call to rex in order, block ls included. JSON is
# the file that block ls prints when it names no window.
check() {
  desc=$1 want=$2 json=$3
  shift 3
  rc=0 arg=${ARG-}
  : > "$tmp/calls"
  env -u REX_BLOCK -u REX_SESSION -u SFY_HOME HOME="$tmp/home" PATH="$here/fake:$PATH" \
    CALLS="$tmp/calls" PANES="$tmp/panes" BLOCK_LS_OUT="$(cat "$json")" "$@" \
    sh "$script" show-main $flags $arg || rc=$?
  got=$(cat "$tmp/calls")
  if [ "$got" = "$want" ]; then echo "ok   $desc"; else
    echo "FAIL $desc: got '$got'"; fail=1
  fi
}

v=$tmp/home/.local/bin/mdwatch
mkdir -p "$tmp/home/.local/bin" "$tmp/bare"
printf '#!/bin/sh\n' > "$v"
chmod +x "$v"
# block ls has no -b flag, so the listing scopes to the session. Without a
# session it uses the default scope. The status pane opens before the notes pane.
ls_b="--autostart=false block ls -s session:1 --json"
ls_s="--autostart=false block ls -s session:1 --json"
ls_none="--autostart=false block ls --json"
check "block anchor, state folder from SFY_HOME" "$ls_b
split -b b1 --split=above --focus=false --label status -- $v /s/status.md
split -b b1 --split=right --focus=false --label notes -- $v /s/notes.md" \
  "$nopanes" REX_BLOCK=b1 REX_SESSION=session:1 SFY_HOME=/s
ARG=/f/app
check "session anchor, state folder from the argument" "$ls_s
split -s session:1 --split=above --focus=false --label status -- $v /f/app/status.md
split -s session:1 --split=right --focus=false --label notes -- $v /f/app/notes.md" \
  "$nopanes" REX_SESSION=session:1
ARG=/f/web
check "argument wins over SFY_HOME" "$ls_s
split -s session:1 --split=above --focus=false --label status -- $v /f/web/status.md
split -s session:1 --split=right --focus=false --label notes -- $v /f/web/notes.md" \
  "$nopanes" REX_SESSION=session:1 SFY_HOME=/f/app
ARG=
check "no state folder, no call, no ~/.sfy fallback" "" "$nopanes" REX_SESSION=session:1
ARG=
# F5: with only REX_BLOCK set, block ls takes the default scope, not an empty session.
check "only REX_BLOCK set" "$ls_none
split -b b1 --split=above --focus=false --label status -- $v /s/status.md
split -b b1 --split=right --focus=false --label notes -- $v /s/notes.md" \
  "$nopanes" REX_BLOCK=b1 SFY_HOME=/s
check "creator_name sfy-status is no status pane" "$ls_b
split -b b1 --split=above --focus=false --label status -- $v /s/status.md
split -b b1 --split=right --focus=false --label notes -- $v /s/notes.md" \
  "$lookalike" REX_BLOCK=b1 REX_SESSION=session:1 SFY_HOME=/s
check "panes with the old labels, no second pair" "$ls_b" "$panes" REX_BLOCK=b1 REX_SESSION=session:1 SFY_HOME=/s
sed -e 's/"sfy-notes"/"notes"/' -e 's/"sfy-status"/"status"/' "$panes" > "$tmp/new-labels.json"
check "panes with the new labels, no second pair" "$ls_b" "$tmp/new-labels.json" REX_BLOCK=b1 REX_SESSION=session:1 SFY_HOME=/s
check "no Rex variables, no call" "" "$panes" SFY_HOME=/s

# Without mdwatch, each pane runs a redraw loop and keeps its label.
loop='sh -c while :; do clear; cat "$1"; sleep 2; done sh'
check "no viewer, redraw loop" "$ls_b
split -b b1 --split=above --focus=false --label status -- $loop /s/status.md
split -b b1 --split=right --focus=false --label notes -- $loop /s/notes.md" \
  "$nopanes" HOME="$tmp/bare" REX_BLOCK=b1 REX_SESSION=session:1 SFY_HOME=/s
check "no viewer, panes exist, no second pair" "$ls_b" "$panes" HOME="$tmp/bare" REX_BLOCK=b1 REX_SESSION=session:1 SFY_HOME=/s

# A lead in leads gets its panes split from its own block. The label check
# reads only its own window.
ls_app="--autostart=false block ls -s leads -w app --json"
ls_web="--autostart=false block ls -s leads -w web --json"
ARG="/f/app app-lead"
check "lead in leads, own window" "$ls_app
$ls_app
split -b block:aaaa --split=above --focus=false --label status -- $v /f/app/status.md
split -b block:aaaa --split=right --focus=false --label notes -- $v /f/app/notes.md" "$nopanes" SFY_HOME=/f/app REX_SESSION=session:1
ARG="/f/web web-lead"
flags="--factory web --agent lead --kind lead"
check "second lead window with both labels gets no panes" "$ls_web
$ls_web" "$nopanes" SFY_HOME=/f/web REX_SESSION=session:1
flags="--factory app --agent lead --kind lead"
ARG="/f/app block:b1"
check "address as name keeps the old path" "$ls_b
split -b b1 --split=above --focus=false --label status -- $v /f/app/status.md
split -b b1 --split=right --focus=false --label notes -- $v /f/app/notes.md" \
  "$nopanes" SFY_HOME=/f/app REX_BLOCK=b1 REX_SESSION=session:1
ARG=

# block ls must never list all sessions (-A), and a failure opens no panes.
grep -q -- ' -A' "$tmp/calls" && { echo "FAIL block ls uses -A"; fail=1; }
: > "$tmp/calls"
rc=0
env -u REX_BLOCK HOME=/h PATH="$here/fake:$PATH" SFY_HOME=/s REX_SESSION=session:1 CALLS="$tmp/calls" \
  BLOCK_LS_RC=2 BLOCK_LS_OUT="rex block ls --json requires one session. Pass -s SESSION" \
  sh "$script" show-main $flags 2>/dev/null || rc=$?
if [ "$rc" -ne 0 ] && ! grep -q '^split' "$tmp/calls"; then echo "ok   block ls fails, exit $rc, no panes"; else
  echo "FAIL block ls failure: rc=$rc calls='$(cat "$tmp/calls")'"; fail=1
fi
exit $fail
