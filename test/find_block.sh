#!/bin/sh
# shellcheck disable=SC2034,SC2317 # the eval'd functions of sfy-rex read the variables
# Checks that sfy-rex alive picks the one pane of a window that a key may reach.
# It calls the pane labelled worker-t1, else the window's only pane. A missing
# window or session gives exit 1 and no call to a pane by its id. A window with
# several panes and none labelled worker-t1 gives exit 2 with a message. The
# replies come from test/fixtures/rex and the fake rex of test/fake.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/sfy-rex
fixtures=$here/fixtures/rex
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/panes/tasks/f"
live=$(cat "$here/process-live.json")
missing=$(cat "$here/process-missing.txt")

fail=0
id=block:00000000-0000-7000-8000-00000000000
look="--autostart=false block ls -s tasks -w f/worker-t1 --json"
several="sfy-rex: f/worker-t1 holds several panes and none is labelled worker-t1"
# check DESCRIPTION WINDOW-FILE WANT-RC WANT-BLOCK WANT-ERR [ENV=VALUE...]
# WINDOW-FILE is the block ls reply of the window, or empty for no window.
# WANT-BLOCK is the id of the pane that alive calls. When it is empty, no call
# may name a pane by its id.
check() {
  desc=$1 file=$2 wantrc=$3 block=$4 wanterr=$5
  shift 5
  rm -f "$tmp/panes/tasks/f/worker-t1"
  [ -z "$file" ] || cp "$file" "$tmp/panes/tasks/f/worker-t1"
  : > "$tmp/calls"
  rc=0
  env CALLS="$tmp/calls" PANES="$tmp/panes" HOME="$tmp/home" PATH="$here/fake:$PATH" "$@" \
    sh "$script" alive --factory f --agent worker-t1 --kind worker f-worker-t1 \
    >/dev/null 2>"$tmp/err" || rc=$?
  err=$(cat "$tmp/err")
  if [ -n "$block" ]; then
    want="$look
--autostart=false block call -b $block process"
    [ "$(cat "$tmp/calls")" = "$want" ] && callsok=1 || callsok=0
  else
    [ "$(head -n 1 "$tmp/calls")" = "$look" ] && ! grep -q -- ' -b ' "$tmp/calls" && callsok=1 || callsok=0
  fi
  if [ "$rc" = "$wantrc" ] && [ "$err" = "$wanterr" ] && [ "$callsok" = 1 ]; then
    echo "ok   $desc"
  else
    echo "FAIL $desc: rc=$rc err='$err' calls='$(cat "$tmp/calls")'"; fail=1
  fi
}

check "one labelled block" "$fixtures/block-ls-one-labelled.json" 0 "${id}1" "" BLOCK_OUT="$live"
check "one unlabelled block alone" "$fixtures/block-ls-one-unlabelled.json" 0 "${id}1" "" BLOCK_OUT="$live"
check "three blocks with the label" "$fixtures/block-ls-three-labelled.json" 0 "${id}2" "" BLOCK_OUT="$live"
check "three blocks without the label" "$fixtures/block-ls-three-unlabelled.json" 2 "" "$several"
check "missing window" "" 1 "" "" BLOCK_OUT="$missing" BLOCK_RC=1
check "missing session" "" 1 "" "" BLOCK_LS_RC=3 BLOCK_LS_OUT="$(cat "$fixtures/block-ls-missing-session.txt")" \
  BLOCK_OUT="$missing" BLOCK_RC=1
# Any other rex error says nothing about the window, so it is not "missing".
check "rex error" "" 2 "" boom BLOCK_LS_RC=1 BLOCK_LS_OUT=boom

# find_block and locate run here as functions of bin/sfy-rex, so a test can give
# them a list of two older labels, which no subcommand passes yet.
eval "$(awk '/^(find_block|labels_of|locate)\(\) \{/,/^}/' "$script")"
MISSING=1 UNCLEAR=2
# The script runs without set -eu, and find_block reads the status of rex and
# an optional fourth argument.
set +eu
rex=$here/fake/rex
export CALLS="$tmp/calls" PANES="$tmp/panes"
mkdir -p "$tmp/panes/s"

# window NAME A B C writes a window whose three panes carry the labels A, B, C.
window() {
  sed -e "s/\"shell\"/\"$2\"/" -e "s/\"worker-t1\"/\"$3\"/" -e "s/\"sfy-notes\"/\"$4\"/" \
    "$fixtures/block-ls-three-labelled.json" >"$tmp/panes/s/$1"
}
# list_check DESCRIPTION A B C WANT: the three panes carry the labels A, B, C.
# The label is want, the older labels are o1 and o2, and WANT is the last digit
# of the id that find_block must print.
list_check() {
  window w "$2" "$3" "$4"
  got=$(find_block s w want "o1
o2") || true
  if [ "$got" = "$id$5" ]; then echo "ok   $1"; else echo "FAIL $1: got '$got'"; fail=1; fi
}
list_check "the label wins over both old labels" o1 o2 want 3
list_check "the first old label wins over the second" o2 o1 other 2
list_check "an old label wins over the other panes" other x o2 3

# locate tries the place of the last version when the new place is missing,
# and only when a version had one.
parse() { kind=task agent=a prefix=''; }
agents_session() { session=old; }
shared_place() { session=s window=gone label=a old_labels='' prev_window=$prev prev_label=old; }
# locate_check DESCRIPTION PREV WANT-RC WANT-ARGS WANT-CALLS
locate_check() {
  desc=$1 prev=$2 wantrc=$3 wantargs=$4 wantcalls=$5
  window prev x old y
  : >"$tmp/calls"
  scope_args=
  got=0
  locate a >/dev/null || got=$?
  n=$(wc -l <"$tmp/calls")
  if [ "$got" = "$wantrc" ] && [ "$scope_args" = "$wantargs" ] && [ "$n" = "$wantcalls" ]; then
    echo "ok   $desc"
  else
    echo "FAIL $desc: rc=$got args='$scope_args' calls=$n"; fail=1
  fi
}
locate_check "locate finds the place of the last version" prev 0 "-b ${id}2" 2
locate_check "locate asks once when there is no such place" "" 0 "-s old -w a" 1
exit $fail
