#!/bin/sh
# Tests bin/lagom-status on a made-up factory folder with a fake sfy. The page
# shows what the sources say now and names each source that it cannot read.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/lagom-status
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
home=$tmp/app
mkdir -p "$tmp/bin" "$home"

# sfy has no running process when SFY_DOWN is set.
cat >"$tmp/bin/sfy" <<'FAKE'
#!/bin/sh
case $1 in
--version) echo 1.2.3 ;;
features)
  process='{}'
  [ -z "${SFY_DOWN:-}" ] || process=null
  echo "{\"version\":1,\"process\":$process}"
  ;;
esac
FAKE
chmod +x "$tmp/bin/sfy"

fail=0
# check DESCRIPTION WANT: run lagom-status on the factory and compare the page.
check() {
  rc=0
  page=$(SFY_HOME="$home" PATH="$tmp/bin:$PATH" sh "$script" 2>&1) || rc=$?
  if [ "$rc" = 0 ] && [ "$page" = "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: rc=$rc"
    printf '%s\n' "$page"
    fail=1
  fi
}

# Eleven open questions and one that is done.
{
  echo '<style>[data-need] { color: red }</style><!-- <div data-need><h3>old</h3></div> -->'
  echo '<div class="need done" data-need><h3>Answered</h3></div>'
  printf '<div class="need" title="a>b" data-need>\n  <div>x</div>\n  <h3>Keep <b>the</b>\n  old &amp; new?\033</h3>\n</div>\n'
  echo '<div data-need><p>no heading</p></div><h2>Not a question</h2>'
  for i in 3 4 5 6 7 8 9 10 11; do echo "<div data-need><h3>Question $i</h3></div>"; done
  echo '<script>$("[data-need]:not(.done)")</script>'
} >"$home/canvas.html"

# Twelve open tasks in mixed order, two queued ones and one that is done.
jq -n '
  def task($id; $state; $kind): {id: "t\($id)", title: "Task \($id)", state: $state, label: $state, wait: {kind: $kind}};
  {version: 1, tasks: ([task(1; "working"; ""), task(2; "review"; "review"), task(3; "approved"; ""),
    task(4; "working"; "blocked"), task(5; "escalated"; "escalated"), task(6; "feedback"; "")]
    + [range(7; 13) | task(.; "working"; "")]
    + [task(13; "queued"; "slot"), task(14; "queued"; ""), task(15; "done"; "")])}' >"$home/status.json"
TZ=UTC touch -t 202601021504 "$home/status.json"
# The page shows the local time, here one hour ahead of UTC.
export TZ=CET-1

waits='Waits for the operator:
- Keep the old & new?
- (no heading)
- Question 3
- Question 4
- Question 5
- Question 6
- Question 7
- Question 8
- Question 9
- Question 10
and 1 more'
tasks='- t4 working: Task 4
- t5 escalated: Task 5
- t3 approved: Task 3
- t2 review: Task 2
- t1 working: Task 1
- t6 feedback: Task 6
- t7 working: Task 7
- t8 working: Task 8
- t9 working: Task 9
- t10 working: Task 10
and 2 more
2 queued'
versions='Versions:
- sfy: 1.2.3'

check "the page shows each part, cut to 10 lines" "$waits

Tasks (state of 2026-01-02 16:04 CET):
$tasks

$versions"

export SFY_DOWN=1
check "a stopped sfy is named with the time of the state" "$waits

Tasks (sfy does not run, state of 2026-01-02 16:04 CET):
$tasks

$versions"

echo '{"version":2,"tasks":[]}' >"$home/status.json"
check "an unreadable status file is named, and no old state shows" "$waits

Tasks:
cannot read status.json: it is not a status file of version 1

$versions"

: >"$home/status.json"
check "an empty status file is named, not shown as no tasks" "$waits

Tasks:
cannot read status.json: it is not a status file of version 1

$versions"

rm "$home/canvas.html"
check "a factory without a canvas has no part for it" "Tasks:
cannot read status.json: it is not a status file of version 1

$versions"

exit $fail
