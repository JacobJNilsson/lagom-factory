# Question screens

`test/lead.sh` runs `lagom-lead question` on these screens and on the screens in `../trust`. Each file is the text of one agent pane.

- `permission.txt` shows a permission prompt for a Bash command.
- `select.txt` shows a numbered choice without a footer.
- `working.txt` shows a session that works, with "esc to interrupt" and a numbered list in its reply. It shows no question.

The screens are written by hand from the wording that Claude Code versions show. No live pane was captured for them. Replace them with real captures from `rex capture --unwrap --trim` or `tmux capture-pane -p -J` when one is at hand.
