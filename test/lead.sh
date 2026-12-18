#!/bin/sh
# Tests bin/lagom-lead against the real sfy-rex with a fake rex and a fake sfy
# that prints a fixed sfy config --json. The factory folder is named app, so the
# lead without an address is the window app of leads.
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
chmod +x "$tmp/bin/sfy"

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
  calls=$(cat "$tmp/calls")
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

NO_HOME=1
check "a missing SFY_HOME exits 64" 64 "" capture

exit $fail
