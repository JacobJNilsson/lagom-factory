#!/bin/sh
# Starts two workers at once against a fake rex that is slow to create the
# session. The start subcommand must create tasks exactly once, also when the
# two starts come from two factories with different TMPDIR values. The lock
# lives under $HOME/.cache/sfy-rex, which every sfy process of one user shares.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-rex
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/home" "$tmp/tmp-a" "$tmp/tmp-b" "$tmp/windows"
export HOME="$tmp/home"
locks=$HOME/.cache/sfy-rex

# The fake keeps one file per factory in $WINDOWS for each window that
# window new opened. block ls finds the window only after that.
cat > "$tmp/bin/rex" <<'STUB'
#!/bin/sh
echo "$*" >> "$CALLS"
case "$*" in
  "window ls "*) [ -e "$SESSION" ] ;;
  "new "*) sleep 1; : > "$SESSION" ;;
  "window new "*) : > "$WINDOWS/${5%%/*}" ;;
  *"block ls "*)
    [ -e "$WINDOWS/${7%%/*}" ] || { echo "Error: window target \"$7\" not found"; exit 3; }
    echo '{"blocks":[{"block_id":"block:1","label":"shell"}]}'
    ;;
esac
STUB
chmod +x "$tmp/bin/rex"

export CALLS="$tmp/calls" SESSION="$tmp/session" WINDOWS="$tmp/windows" PATH="$tmp/bin:$PATH"
: > "$CALLS"
TMPDIR=$tmp/tmp-a sh "$script" start --factory factory-a --agent worker-a --kind worker factory-a-worker-a /work/d echo hi &
TMPDIR=$tmp/tmp-b sh "$script" start --factory factory-b --agent worker-b --kind worker factory-b-worker-b /work/d echo hi &
wait
creates=$(grep -c '^new tasks --window sfy-rex ' "$CALLS" || true)
windows=$(grep -c '^window new -s tasks ' "$CALLS" || true)
if [ "$creates" = 1 ] && [ "$windows" = 2 ]; then
  echo "ok   two concurrent starts from two factories create tasks once"
else
  echo "FAIL session created $creates times, $windows windows"
  echo "rex calls:"; cat "$CALLS"
  exit 1
fi
left=$(find "$tmp/tmp-a" "$tmp/tmp-b" "$locks" -type f)
if [ -z "$left" ]; then
  echo "ok   the starts leave no lock in TMPDIR or in the lock folder"
else
  echo "FAIL a lock file remains: $left"; exit 1
fi

# Each session has its own lock. A held leads lock must not delay a start in
# tasks.
: > "$CALLS"
rm -f "$SESSION"
: > "$locks/leads-start.lock"
begin=$(date +%s)
sh "$script" start --factory work --agent worker-a --kind worker work-worker-a /work/d echo hi
took=$(($(date +%s) - begin))
if [ "$took" -lt 5 ] && grep -q '^new tasks' "$CALLS" && [ -f "$locks/leads-start.lock" ]; then
  echo "ok   a held leads lock does not block tasks"
else
  echo "FAIL the start waited $took s or missed tasks"; exit 1
fi
