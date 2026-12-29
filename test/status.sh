#!/bin/sh
# Tests bin/lagom-status on a made-up factory folder with a fake sfy, a fake gh
# and a fake claude. The page shows what the sources say now and names each
# source that it cannot read.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../bin/lagom-status
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
home=$tmp/app
mkdir -p "$tmp/bin" "$tmp/tools" "$home"

# The PATH of the command holds the fakes and these tools only, so a gh or a
# claude of this machine never runs.
for tool in sh cat sleep perl jq awk sed sort cut date grep git; do
  ln -s "$(command -v "$tool")" "$tmp/tools/$tool"
done

# sfy has no running process when SFY_DOWN is set, and does not answer when
# SFY_HANG is set.
cat >"$tmp/bin/sfy" <<'FAKE'
#!/bin/sh
[ -z "${SFY_HANG:-}" ] || sleep 30
case $1 in
--version) echo 1.2.3 ;;
features)
  process='{}'
  [ -z "${SFY_DOWN:-}" ] || process=null
  echo "{\"version\":1,\"process\":$process}"
  ;;
esac
FAKE
# gh lists twelve pull requests for acme/app and fails for any other repo. With
# GH_EXIT set, each list call exits with that code.
cat >"$tmp/bin/gh" <<'FAKE'
#!/bin/sh
[ "$1" != --version ] || { echo 'gh version 2.0'; exit; }
echo "$4" >>"$CALLS"
[ -z "${GH_EXIT:-}" ] || exit "$GH_EXIT"
if [ "$4" != https://github.com/acme/app ]; then
  echo "GraphQL: Could not resolve to a Repository" >&2
  exit 1
fi
jq -cn '
  def run($c): {status: "COMPLETED", conclusion: $c};
  def pr($n; $title; $state; $checks): {number: $n, title: $title, mergeStateStatus: $state, statusCheckRollup: $checks};
  [pr(1; "One"; "CLEAN"; [run("SUCCESS"), {state: "SUCCESS"}]),
    pr(2; "Two"; "BEHIND"; [run("CANCELLED"), {state: "FAILURE"}]),
    pr(3; "Three"; "CLEAN"; [run("SUCCESS"), {status: "IN_PROGRESS", conclusion: ""}]),
    pr(4; "Keep\u001b the order"; "CLEAN"; [run("SUCCESS"), run("CANCELLED")])]
  + [range(5; 13) | pr(.; "More"; "CLEAN"; [])]'
FAKE
# claude shows the folder it runs in and what it reads from standard input.
cat >"$tmp/bin/claude" <<'FAKE'
#!/bin/sh
echo "3.0 in $PWD [$(cat)]"
echo "second line"
FAKE
chmod +x "$tmp/bin/sfy" "$tmp/bin/gh" "$tmp/bin/claude"

fail=0
# check DESCRIPTION WANT: run lagom-status on the factory and compare the page.
check() {
  : >"$tmp/calls"
  rc=0
  page=$(echo typed | SFY_HOME="$home" CALLS="$tmp/calls" PATH="$tmp/bin:$tmp/tools" sh "$script" 2>&1) || rc=$?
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

# Twelve open tasks in mixed order, two queued ones and one that is done. The
# tasks use two repos, and one task names a local clone of the first one.
jq -n '
  def task($id; $state; $kind): {id: "t\($id)", title: "Task \($id)", state: $state, label: $state, wait: {kind: $kind}};
  {version: 1, tasks: ([task(1; "working"; ""), task(2; "review"; "review"), task(3; "approved"; ""),
    task(4; "working"; "blocked"), task(5; "escalated"; "escalated"), task(6; "feedback"; "")]
    + [range(7; 13) | task(.; "working"; "")]
    + [task(13; "queued"; "slot"), task(14; "queued"; ""), task(15; "done"; "")])}' >"$home/status.json"
TZ=UTC touch -t 202601021504 "$home/status.json"
cp -p "$home/status.json" "$tmp/status.json"
# The page shows the local time, here one hour ahead of UTC.
export TZ=CET-1
git init -q "$tmp/clone"
git -C "$tmp/clone" remote add origin https://github.com/acme/app.git
for i in 1 2 3 5 6 7 8 9 10 11 12; do
  mkdir -p "$home/tasks/t$i"
  printf '# Task\n\n## Repo\n\nhttps://github.com/acme/app\n' >"$home/tasks/t$i/task.md"
done
printf '## Repo\n\n%s\n' "$tmp/clone" >"$home/tasks/t1/task.md"
mkdir -p "$home/tasks/t4"
printf '## Repo\n\nhttps://github.com/acme/gone.git\n' >"$home/tasks/t4/task.md"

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
pulls='Open pull requests (behind: only where GitHub reports it):
- gone: cannot read: GraphQL: Could not resolve to a Repository
- app #1: One (checks pass)
- app #2: Two (checks fail, behind)
- app #3: Three (checks run)
- app #4: Keep the order (checks cancelled)
- app #5: More (no checks)
- app #6: More (no checks)
- app #7: More (no checks)
- app #8: More (no checks)
- app #9: More (no checks)
and 3 more'
unknown='Tasks:
cannot read status.json: it is not a status file of version 1

Open pull requests (behind: only where GitHub reports it):
cannot read: the tasks are unknown'
versions='Versions:
- sfy: 1.2.3
- gh: gh version 2.0
- claude: 3.0 in / []'

check "the page shows all four parts, cut to 10 lines each" "$waits

Tasks (state of 2026-01-02 16:04 CET):
$tasks

$pulls

$versions"
if [ "$(sort "$tmp/calls")" != "https://github.com/acme/app
https://github.com/acme/gone" ]; then
  echo "FAIL not one gh call for each repo: $(cat "$tmp/calls")"
  fail=1
fi

export GH_EXIT=4 SFY_DOWN=1
check "a gh without a login is one line, and a stopped sfy is named" "$waits

Tasks (sfy does not run, state of 2026-01-02 16:04 CET):
$tasks

Open pull requests (behind: only where GitHub reports it):
cannot read: gh is not logged in

$versions"
unset GH_EXIT SFY_DOWN

echo '{"version":2,"tasks":[]}' >"$home/status.json"
check "an unreadable status file is named, and no old state shows" "$waits

$unknown

$versions"

: >"$home/status.json"
check "an empty status file is named, not shown as no tasks" "$waits

$unknown

$versions"

rm "$home/canvas.html" "$tmp/bin/claude"
check "no canvas gives no part, and a program that is not installed no line" "$unknown

Versions:
- sfy: 1.2.3
- gh: gh version 2.0"

# A copy with a limit of 1 second keeps the test fast.
sed 's/^TIME_LIMIT=5$/TIME_LIMIT=1/' "$script" >"$tmp/quick"
script=$tmp/quick
cp -p "$tmp/status.json" "$home/status.json"
export SFY_HANG=1
check "an sfy that does not answer is cut off" "Tasks (cannot tell whether sfy runs, state of 2026-01-02 16:04 CET):
$tasks

$pulls

Versions:
- sfy: cannot read: no answer in 1 seconds
- gh: gh version 2.0"

exit $fail
