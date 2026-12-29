#!/bin/sh
# Checks the lagom defaults: every link resolves, every link into shared/
# reaches its file, each shared rule sits in one file, the worker and reviewer
# prompts name the merge-risk section, no file uses a name that sfy dropped, the lead may run the gh commands
# of the pull request flow except gh pr merge, and the lead is told to run lagom-status and may run it.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

for link in $(find "$repo/defaults" -type l); do
	[ -e "$link" ] || fail "dangling link $link"
done

prompts="$repo/defaults/prompts"
shared_links="worker writing.md
reviewer writing.md
worker merge-risk-rating.md
reviewer merge-risk-rating.md
lead pr-size.md
worker pr-size.md
reviewer pr-size.md
lead vertical-slices.md
worker vertical-slices.md
worker scratch-files.md
reviewer scratch-files.md"
printf '%s\n' "$shared_links" | while read -r kind file; do
	f="$prompts/$kind.d/$file"
	[ -L "$f" ] || fail "$kind.d/$file is not a link"
	[ "$(readlink "$f")" = "../shared/$file" ] || fail "$kind.d/$file does not link to ../shared/$file"
	cmp -s "$f" "$prompts/shared/$file" || fail "$kind.d/$file does not reach shared/$file"
done
for f in "$prompts"/shared/*; do
	printf '%s\n' "$shared_links" | grep -q " $(basename "$f")\$" || fail "shared/$(basename "$f") is not in the table of links"
done

shared_phrases="Rate the overall risk by these rules
Impact and verification weigh most
A change with a one-way door is at least medium
A change to auth, secrets or another sensitive path without a test is high
The sensitive paths are auth, permissions, secrets
400 hand-written changed lines
A vertical slice is a thin change
Never extract or write into an existing folder"
printf '%s\n' "$shared_phrases" | while read -r phrase; do
	n=$(find "$prompts" -type f -exec grep -lF "$phrase" {} + | wc -l)
	[ "$n" -eq 1 ] || fail "$n files under defaults/prompts hold: $phrase"
done
for kind in worker reviewer; do
	grep -rqF '## Merge risk' "$repo/defaults/prompts/$kind.d" || fail "$kind.d names no ## Merge risk section"
done
grep -rqF 'must stay under 10' "$prompts/worker.d" || fail "worker.d states no time budget for tests"
grep -rqF 'name the fast test' "$prompts/reviewer.d" || fail "reviewer.d does not fail a slow test that a fast test replaces"
[ -d "$repo/defaults/prompts/lead.d" ] || fail "no defaults/prompts/lead.d"
for phrase in 'reports no checks' 'If `gh pr merge` fails' 'gh pr merge <n> --rebase --match-head-commit'; do
	grep -qF "$phrase" "$repo/defaults/prompts/lead.d/pull-request.md" || fail "lead.d/pull-request.md does not say: $phrase"
done
for phrase in 'full user rights' '## Unsandboxed' 'go mod download'; do
	grep -qF "$phrase" "$repo/defaults/prompts/lead.d/unsandboxed.md" || fail "lead.d/unsandboxed.md does not say: $phrase"
done
if grep -rnF 'gh repo clone' "$prompts/worker.d" "$prompts/reviewer.d"; then
	fail "a worker or reviewer prompt holds gh repo clone"
fi
grep -qF -- '--no-hardlinks' "$prompts/worker.d/plan-tasks.md" || fail "worker.d/plan-tasks.md does not name --no-hardlinks"
grep -qF 'plan-repos/' "$prompts/lead.d/plan-first.md" || fail "lead.d/plan-first.md does not name plan-repos/"
# The operator who uses the web page cannot open notes.md.
for phrase in 'Questions tab' 'With a canvas, never name `notes.md`'; do
	grep -qF "$phrase" "$prompts/lead.d/notes.md" || fail "lead.d/notes.md does not say: $phrase"
done
[ ! -e "$repo/defaults/prompts/main.d" ] || fail "defaults/prompts/main.d still exists"
if grep -rnF 'main.d/' "$repo/defaults/prompts"; then
	fail "a file under defaults/prompts names main.d/"
fi

for f in defaults/config.toml machine/rex.toml; do
	if grep -Eq '^\[?session_settings\.main\]|^main[ =]|show_main' "$repo/$f"; then
		fail "$f uses an old name (main key or show_main)"
	fi
done

if grep -Eq '^multiplexer[ =]|^\[multiplexers' "$repo/defaults/config.toml"; then
	fail "defaults/config.toml holds a machine setting"
fi
grep -q '^multiplexer = "rex"' "$repo/machine/rex.toml" || fail "machine/rex.toml has no multiplexer"
grep -q '^show_lead = .*show-main .*{home} {name}' "$repo/machine/rex.toml" || fail "machine/rex.toml has no show_lead with {home} and {name}"

lead_table=$(awk '/^\[/ { in_lead = ($0 == "[session_settings.lead]") } in_lead' "$repo/defaults/config.toml")
printf '%s\n' "$lead_table" | grep -Eq '^env = \{ CLAUDE_CODE_EXPERIMENTAL_CODE_MODE = "1" \}$' || fail "the lead table in defaults/config.toml does not set CLAUDE_CODE_EXPERIMENTAL_CODE_MODE = \"1\""
for kind in worker reviewer; do
	if awk -v t="[session_settings.$kind]" '/^\[/ { in_t = ($0 == t) } in_t' "$repo/defaults/config.toml" | grep -q CODE_MODE; then
		fail "the $kind table in defaults/config.toml sets Code Mode"
	fi
done

# Only the lead leaves fullscreen mode, so that its output stays in the scrollback.
rex_lead_table=$(awk '/^\[/ { in_lead = ($0 == "[session_settings.lead]") } in_lead' "$repo/machine/rex.toml")
printf '%s\n' "$rex_lead_table" | grep -Fxq 'env = { CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN = "1" }' || fail "the lead table in machine/rex.toml does not set CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN = \"1\""
for kind in worker reviewer; do
	if awk -v t="[session_settings.$kind]" '/^\[/ { in_t = ($0 == t) } in_t' "$repo/machine/rex.toml" | grep -q ALTERNATE_SCREEN; then
		fail "the $kind table in machine/rex.toml disables the alternate screen"
	fi
done

lead_rules=$(awk '/^\[/ { in_rules = ($0 == "[session_rules.lead]") } in_rules' "$repo/defaults/config.toml")
printf '%s\n' "$lead_rules" | grep -Fxq 'allow = ["Bash(gh pr list *)", "Bash(gh pr view *)", "Bash(gh pr checks *)", "Bash(gh pr update-branch *)", "Bash(lagom-status)"]' || fail "[session_rules.lead] in defaults/config.toml does not allow exactly the gh pr list, view, checks and update-branch commands and lagom-status"
grep -qF 'lagom-status' "$prompts/lead.d/status.md" || fail "lead.d/status.md does not name lagom-status"

worker_rules=$(awk '/^\[/ { in_rules = ($0 == "[session_rules.worker]") } in_rules' "$repo/defaults/config.toml")
printf '%s\n' "$worker_rules" | grep -Fxq 'allow = ["Bash(git fetch origin)", "Bash(gh pr list --head *)", "Bash(gh pr create --title * --body-file pr-body.md)"]' || fail "[session_rules.worker] in defaults/config.toml does not allow exactly git fetch origin, gh pr list --head and gh pr create"
printf '%s\n' "$worker_rules" | grep -Fxq 'excluded_commands = ["git fetch origin", "gh pr list --head *", "gh pr create --title * --body-file pr-body.md"]' || fail "[session_rules.worker] in defaults/config.toml does not exclude exactly git fetch origin, gh pr list --head and gh pr create"
reviewer_rules=$(awk '/^\[/ { in_rules = ($0 == "[session_rules.reviewer]") } in_rules' "$repo/defaults/config.toml")
printf '%s\n' "$reviewer_rules" | grep -Fxq 'allow = ["Bash(gh pr view *)", "Bash(gh pr diff *)", "Bash(gh pr checks *)"]' || fail "[session_rules.reviewer] in defaults/config.toml does not allow exactly gh pr view, diff and checks"
printf '%s\n' "$reviewer_rules" | grep -Fxq 'excluded_commands = ["gh pr view *", "gh pr diff *", "gh pr checks *"]' || fail "[session_rules.reviewer] in defaults/config.toml does not exclude exactly gh pr view, diff and checks"

# Each excluded pattern needs a Bash(...) allow rule, and no table may hold a broad pattern.
for rules in "$worker_rules" "$reviewer_rules"; do
	printf '%s\n' "$rules" | grep -E '^excluded_commands' | grep -o '"[^"]*"' | tr -d '"' | while read -r pattern; do
		printf '%s\n' "$rules" | grep -E '^allow' | grep -qF "\"Bash($pattern)\"" || fail "excluded pattern has no allow rule: $pattern"
	done
	for broad in '"gh *"' '"gh pr *"' '"gh api' '"git clone'; do
		if printf '%s\n' "$rules" | grep -qF "$broad"; then
			fail "a session_rules table holds a broad pattern: $broad"
		fi
	done
done

pr_prompt="$repo/defaults/prompts/worker.d/pull-request.md"
for form in "gh pr create --title '<title>' --body-file pr-body.md" "gh pr create --title '<title>' --base <branch> --body-file pr-body.md"; do
	grep -qF "\`$form\`" "$pr_prompt" || fail "worker.d/pull-request.md does not hold the form: $form"
done

echo "ok"
