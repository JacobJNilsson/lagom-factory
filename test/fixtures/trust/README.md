# Trust dialog screens

`test/trust.sh` runs the detector of `bin/lagom-trust` on these screens. Each file is the text of one agent pane.

- `dialog.txt` shows the newer wording, which starts with "Accessing workspace:".
- `dialog-old.txt` shows the older wording, "Do you trust the files in this folder?". Its folder holds a space.
- `dialog-cursor-no.txt` shows the dialog with the cursor on "No, exit".
- `dialog-repo-no.txt` shows the wording "Trust this repository?" with the cursor on "No, exit". Its folder wraps over two lines.
- `dialog-repo-yes.txt` shows the same wording with the cursor on yes. Its folder is on one line.
- `dialog-folder-no.txt` shows the wording "Trust this folder?" with the cursor on "No, exit". Its folder wraps over two lines.
- `dialog-folder-yes.txt` shows the same wording with the cursor on yes. Its folder is on one line.
- `prompt.txt` shows a session after the dialog, at the input prompt.

`rex-window-ls.json` is a real reply of `rex window ls --json`, with its session and window labels renamed to start with `acme-`.

The screens are written by hand from the wording that Claude Code versions show. No live pane was captured for them, because the worker sandbox cannot run a terminal multiplexer. Replace them with real captures from `rex capture --unwrap --trim` or `tmux capture-pane -p -J` when one is at hand.
