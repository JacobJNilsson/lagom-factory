#!/bin/sh
# Checks that find_block in bin/sfy-rex picks the one pane of a window that a
# key may reach. It prints the id of the block labelled worker-t1, else the id
# of the window's only block. It returns 1 when the window or the session is
# missing, and 2 with a message when the window holds several panes and none
# carries the label. The replies come from test/fixtures/rex.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-rex
fixtures=$here/fixtures/rex
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"

cat > "$tmp/bin/rex" <<'STUB'
#!/bin/sh
echo "$*" >> "$CALLS"
cat "$BLOCK_LS_OUT"
exit "${BLOCK_LS_RC:-0}"
STUB
chmod +x "$tmp/bin/rex"

fail=0
id=block:00000000-0000-7000-8000-00000000000
several="sfy-rex: f/worker-t1 holds several panes and none is labelled worker-t1"
# check DESCRIPTION FIXTURE REX-RC WANT-OUT WANT-RC WANT-ERR
check() {
  : > "$tmp/calls"
  rc=0
  CALLS="$tmp/calls" BLOCK_LS_OUT=$2 BLOCK_LS_RC=$3 SFY_REX_SOURCE=1 \
    sh -c '. "$1"; rex=$2; find_block tasks f/worker-t1 worker-t1' sh "$script" "$tmp/bin/rex" \
    >"$tmp/out" 2>"$tmp/err" || rc=$?
  out=$(cat "$tmp/out") err=$(cat "$tmp/err") calls=$(cat "$tmp/calls")
  if [ "$out" = "$4" ] && [ "$rc" = "$5" ] && [ "$err" = "$6" ] &&
    [ "$calls" = "--autostart=false block ls -s tasks -w f/worker-t1 --json" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: rc=$rc out='$out' err='$err' calls='$calls'"; fail=1
  fi
}

check "one labelled block" "$fixtures/block-ls-one-labelled.json" 0 "${id}1" 0 ""
check "one unlabelled block alone" "$fixtures/block-ls-one-unlabelled.json" 0 "${id}1" 0 ""
check "three blocks with the label" "$fixtures/block-ls-three-labelled.json" 0 "${id}2" 0 ""
check "three blocks without the label" "$fixtures/block-ls-three-unlabelled.json" 0 "" 2 "$several"
check "missing window" "$fixtures/block-ls-missing-window.txt" 3 "" 1 ""
check "missing session" "$fixtures/block-ls-missing-session.txt" 3 "" 1 ""
# Any other rex error says nothing about the window, so it is not "missing".
echo boom > "$tmp/boom.txt"
check "rex error" "$tmp/boom.txt" 1 "" 2 boom
exit $fail
