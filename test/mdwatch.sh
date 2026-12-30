#!/bin/sh
# Tests bin/mdwatch with a fake glow, less, stat and stty on PATH. The link and
# fallback cases use the one-shot mode, --render, which needs no less, stat or stty.
# The fake stat prints the next line of $STAT_SCRIPT on each call and repeats
# the last line, so a test controls the change key per check.
# The fake less logs its arguments, copies the file it was given, removes
# $LESS_RM when set, stays open for $LESS_SECS seconds and logs "end" when
# nobody ended it first. An ended less logs no "end".
# The fake sleep logs its argument to $SLEEP_LOG and then sleeps.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
mdwatch="$here/../bin/mdwatch"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/fake" "$tmp/nogl"
printf '# hello\n' > "$tmp/doc.md"

cat > "$tmp/fake/glow" <<'STUB'
#!/bin/sh
echo "glow $*" >> "$GLOW_CALLS"
echo "GLOW-RENDER"
# Like glow, print the rendered file after the marker. glow gets the file last.
for last; do :; done
cat "$last"
STUB
cat > "$tmp/fake/less" <<'STUB'
#!/bin/sh
echo "start $*" >> "$LESS_LOG"
for last; do :; done
cat "$last" >> "$LESS_SHOWN"
trap 'exit 0' TERM
[ -z "${LESS_RM:-}" ] || rm -rf "$LESS_RM"
sleep "$LESS_SECS" &
wait $!
echo end >> "$LESS_LOG"
STUB
# GNU mode answers -c. BSD mode refuses -c and answers -f.
cat > "$tmp/fake/stat" <<'STUB'
#!/bin/sh
case $1 in
  -c) [ "${STAT_MODE:-gnu}" = gnu ] || exit 1; prefix=gnu ;;
  -f) prefix=bsd ;;
esac
n=$(cat "$STAT_COUNT" 2>/dev/null || echo 0)
n=$((n + 1))
echo "$n" > "$STAT_COUNT"
line=$(sed -n "${n}p" "$STAT_SCRIPT")
[ -n "$line" ] || line=$(tail -n 1 "$STAT_SCRIPT")
echo "$prefix $line"
STUB
# The fake stty answers "size" with 24 rows and the next line of $COL_SCRIPT.
cat > "$tmp/fake/stty" <<'STUB'
#!/bin/sh
n=$(cat "$COL_COUNT" 2>/dev/null || echo 0)
n=$((n + 1))
echo "$n" > "$COL_COUNT"
line=$(sed -n "${n}p" "$COL_SCRIPT")
[ -n "$line" ] || line=$(tail -n 1 "$COL_SCRIPT")
echo "24 $line"
STUB
cat > "$tmp/fake/sleep" <<STUB
#!/bin/sh
echo "\$1" >> "\${SLEEP_LOG:-/dev/null}"
exec "$(command -v sleep)" "\$1"
STUB
chmod +x "$tmp/fake/glow" "$tmp/fake/less" "$tmp/fake/stat" "$tmp/fake/stty" "$tmp/fake/sleep"
# A PATH with only cat, so no glow.
ln -s "$(command -v cat)" "$tmp/nogl/cat"

fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
# count WORD: how many less runs logged WORD at the start of a line.
count() { grep -c "^$1" "$tmp/less.log" || true; }
draws() { wc -l < "$tmp/calls" | tr -d ' '; }
# tally: the render, end and stty call counts of the last run, for a failure message.
tally() { echo "$(draws) renders, $(count end) ends, $(cat "$casedir/ccount" 2>/dev/null || echo 0) stty calls"; }

# run PATH PASSES MODE STAT-LINES COLS-LINES
# Each run counts stat and stty calls in a fresh folder, $casedir. A fake stat
# or stty that outlives its run then writes into that run's folder and leaves
# the next run's counters alone.
# The viewer shows $doc and checks it every $interval seconds. An empty
# $interval leaves the default. The fake less removes $less_rm.
doc="$tmp/doc.md"
interval=0.1
less_rm=""
run() {
	: > "$tmp/calls"; : > "$tmp/less.log"; : > "$tmp/shown"
	casedir=$(mktemp -d "$tmp/case.XXXXXX")
	printf '%s\n' "$4" > "$tmp/sscript"
	printf '%s\n' "$5" > "$tmp/cscript"
	env PATH="$1" GLOW_CALLS="$tmp/calls" STAT_MODE="$3" STAT_COUNT="$casedir/scount" \
		STAT_SCRIPT="$tmp/sscript" COL_COUNT="$casedir/ccount" COL_SCRIPT="$tmp/cscript" \
		LESS_LOG="$tmp/less.log" LESS_SHOWN="$tmp/shown" LESS_SECS=2 LESS_RM="$less_rm" \
		SLEEP_LOG="$casedir/sleeps" TMPDIR="$tmp" MDWATCH_TTY=/dev/null \
		MDWATCH_INTERVAL="$interval" MDWATCH_PASSES="$2" /bin/sh "$mdwatch" "$doc" > "$tmp/out" 2>&1
}

fakepath="$tmp/fake:$PATH"

# An unchanged key leaves the first less open until it ends on its own.
run "$fakepath" 1 gnu "10 t" 120
[ "$(count start)" = 1 ] && [ "$(count end)" = 1 ] && ok "unchanged key keeps less open" || bad "unchanged key: $(tally)"
[ "$(draws)" = 1 ] && ok "unchanged key renders once" || bad "unchanged key: $(draws) renders"
grep -q GLOW-RENDER "$tmp/shown" && ok "less shows the glow output" || bad "glow output missing: $(cat "$tmp/shown")"
grep -q -- '-w 120' "$tmp/calls" && ok "glow gets the pane width" || bad "glow width: $(cat "$tmp/calls")"
grep -q -- '^start -R -S -c ' "$tmp/less.log" && ok "less starts from the top with -R -S -c" || bad "less args: $(cat "$tmp/less.log")"

# With no interval set, the watcher waits 5 seconds between two checks.
interval=""
run "$fakepath" 1 gnu "10 t" 120
grep -qx 5 "$casedir/sleeps" && ok "default interval is 5 seconds" || bad "default interval: slept $(cat "$casedir/sleeps")"
interval=0.1

# The viewer ends when the folder of its file is gone. The cap of 2 renders
# stops a viewer that renders again instead.
mkdir "$tmp/gone"
cp "$tmp/doc.md" "$tmp/gone/doc.md"
doc="$tmp/gone/doc.md" less_rm="$tmp/gone"
run "$fakepath" 2 gnu "10 t" 120 && status=0 || status=$?
[ "$status" = 0 ] && [ "$(count start)" = 1 ] && [ "$(count end)" = 0 ] && ok "removed folder ends the viewer" || bad "removed folder: status $status, $(tally)"
ls "$tmp"/mdwatch.* >/dev/null 2>&1 && bad "removed folder left a temp file" || ok "removed folder leaves no temp file"

# sfy replaces a file when it writes it, so a missing file in a folder that
# exists renders again and leaves the viewer running.
cp "$tmp/doc.md" "$tmp/replaced.md"
doc="$tmp/replaced.md" less_rm="$tmp/replaced.md"
run "$fakepath" 2 gnu "10 t" 120
[ "$(count start)" = 2 ] && ok "missing file keeps the viewer running" || bad "missing file: $(tally)"
doc="$tmp/doc.md" less_rm=""

# A change ends the first less, and the second render shows it again.
run "$fakepath" 2 gnu "10 t
11 t" 120
[ "$(draws)" = 2 ] && [ "$(count start)" = 2 ] && [ "$(count end)" = 1 ] && ok "file change ends less and renders again" || bad "file change: $(tally)"

# BSD stat: -c fails, -f answers.
run "$fakepath" 1 bsd "11 1767225600.5" 120
[ "$(draws)" = 1 ] && [ "$(count end)" = 1 ] && ok "BSD stat fallback gives a stable key" || bad "BSD fallback: $(tally)"
run "$fakepath" 2 bsd "11 1767225600.5
11 1767225600.9" 120
[ "$(draws)" = 2 ] && [ "$(count end)" = 1 ] && ok "BSD stat change renders again" || bad "BSD change: $(tally)"

# A width change ends less. The first key sees 80 columns, then 100 follow.
run "$fakepath" 2 gnu "10 t" "80
100"
[ "$(draws)" = 2 ] && [ "$(count end)" = 1 ] && ok "width change renders again" || bad "width change: $(tally)"

# rend PATH FILE: one render to $tmp/rendered with the one-shot mode. The fake
# less, stat and stty are not needed.
rend() {
	: > "$tmp/calls"
	env PATH="$1" GLOW_CALLS="$tmp/calls" TMPDIR="$tmp" MDWATCH_TTY=/dev/null \
		/bin/sh "$mdwatch" --render "$2" > "$tmp/rendered" 2> "$tmp/rendered.err"
}

# With glow, the output holds the glow render at the default width.
rend "$fakepath" "$tmp/doc.md"
grep -q GLOW-RENDER "$tmp/rendered" && ok "render: output holds the glow output" || bad "render: $(cat "$tmp/rendered")"
grep -q -- '-w 80' "$tmp/calls" && ok "render: glow gets -w 80" || bad "render width: $(cat "$tmp/calls")"

# Without glow, the output is the file byte for byte.
rend "$tmp/nogl" "$tmp/doc.md"
cmp -s "$tmp/doc.md" "$tmp/rendered" && ok "render: no glow prints the file" || bad "render no glow: $(cat "$tmp/rendered") $(cat "$tmp/rendered.err")"

# An unreadable file gives a non-zero status.
rend "$tmp/nogl" "$tmp/missing.md" && bad "render: missing file exits 0" || ok "render: missing file fails"

# Links: a reference link and an inline link become OSC 8 hyperlinks. The URL
# text disappears and the definition line does not render. A code span, a
# fenced block and an image keep their text.
cat > "$tmp/doc.md" <<'DOC'
See [\[2\]][2] and [inline text](https://example.com/inline "title") here.
Code `[x](https://example.com/code)` stays.
An image ![alt text](https://example.com/img.png) stays.

```
[fenced](https://example.com/fenced)
```

[2]: https://example.com/ref
DOC
rend "$fakepath" "$tmp/doc.md"
esc=$(printf '\033')
shown=$(sed "s/$esc\\\\/<ST>/g; s/$esc]8;;/<OSC>/g" "$tmp/rendered")
case $shown in *'<OSC>https://example.com/ref<ST>\[2\]<OSC><ST>'*) ok "reference link becomes OSC 8" ;; *) bad "reference link: $shown" ;; esac
case $shown in *'<OSC>https://example.com/inline<ST>inline text<OSC><ST>'*) ok "inline link becomes OSC 8" ;; *) bad "inline link: $shown" ;; esac
visible=$(printf '%s\n' "$shown" | sed 's/<OSC>[^<]*<ST>//g')
case $visible in *example.com/ref* | *example.com/inline*) bad "URL text still visible: $visible" ;; *) ok "no visible URL text" ;; esac
case $visible in *'[2]: '*) bad "definition line rendered: $visible" ;; *) ok "definition line dropped" ;; esac
case $visible in *'`[x](https://example.com/code)`'*) ok "code span untouched" ;; *) bad "code span: $visible" ;; esac
case $visible in *'[fenced](https://example.com/fenced)'*) ok "fenced block untouched" ;; *) bad "fenced block: $visible" ;; esac
case $visible in *'![alt text](https://example.com/img.png)'*) ok "image untouched" ;; *) bad "image: $visible" ;; esac
case $shown in *'<OSC>https://example.com/img.png'*) bad "image became a hyperlink: $shown" ;; *) ok "image gets no hyperlink" ;; esac

# With the real glow, a long URL must not wrap the text. The markers count as
# zero width, so the text lines match a render of the same text without links.
if command -v glow >/dev/null 2>&1; then
	printf 'Words fill this line up to the edge of the pane and then the link [wraps around here](https://example.com/a/very/long/url/that/is/long/enough/to/wrap/twice/over/and/over) ok.\n' > "$tmp/doc.md"
	printf 'Words fill this line up to the edge of the pane and then the link wraps around here ok.\n' > "$tmp/plain.md"
	rend "$PATH" "$tmp/doc.md" || true
	glow -s dark -w 80 "$tmp/plain.md" 2>/dev/null | sed "s/$esc\\[[0-9;]*m//g" | tr -s ' ' | sed 's/ $//' > "$tmp/want"
	sed "s/$esc\\[[0-9;]*m//g; s/$esc]8;;[^$esc]*$esc\\\\//g" "$tmp/rendered" | tr -s ' ' | sed 's/ $//' > "$tmp/got"
	grep -q "$esc]8;;https://example.com/a/very" "$tmp/rendered" && ok "real glow: hyperlink emitted" || bad "real glow: $(cat -v "$tmp/rendered")"
	[ "$(wc -l < "$tmp/got")" = "$(wc -l < "$tmp/want")" ] && ok "real glow: hidden URL does not change wrapping" || bad "real glow wrap: $(cat -v "$tmp/got") / $(cat -v "$tmp/want")"
else
	echo "skip real glow test: glow unavailable"
fi

# A render leaves no temp file behind.
ls "$tmp"/mdwatch.* >/dev/null 2>&1 && bad "render left a temp file" || ok "render leaves no temp file"

# The temp file goes away when the script ends.
ls "$tmp"/mdwatch.* >/dev/null 2>&1 && bad "temp file left behind" || ok "temp file removed"

# Background width: run in a real pty that is 113 columns wide. The watcher
# subshell must read the same width as the foreground, so a quiet file leaves
# less open. With the old tput cols the watcher saw 80 and ended less at once.
if command -v script >/dev/null 2>&1 && script -qc true /dev/null >/dev/null 2>&1; then
	mkdir "$tmp/pty"
	cp "$tmp/fake/less" "$tmp/fake/glow" "$tmp/pty/"
	: > "$tmp/less.log"; : > "$tmp/shown"; : > "$tmp/calls"
	script -qc "sh -c 'stty cols 113; env TERM=xterm PATH=\"$tmp/pty:\$PATH\" GLOW_CALLS=\"$tmp/calls\" LESS_LOG=\"$tmp/less.log\" LESS_SHOWN=\"$tmp/shown\" LESS_SECS=2 TMPDIR=\"$tmp\" MDWATCH_INTERVAL=0.1 MDWATCH_PASSES=1 sh \"$mdwatch\" \"$tmp/doc.md\"'" /dev/null > "$tmp/out" 2>&1 || true
	[ "$(count start)" = 1 ] && [ "$(count end)" = 1 ] && ok "pty: width 113 does not restart less" || bad "pty: $(draws) renders, $(count end) ends"
	grep -q -- '-w 113' "$tmp/calls" && ok "pty: glow gets the real width" || bad "pty glow: $(cat "$tmp/calls")"
else
	echo "skip pty test: script -c unavailable"
fi

exit $fail
