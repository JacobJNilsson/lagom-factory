# Rex block listings

`test/find_block.sh` runs `find_block` of `bin/sfy-rex` on these replies. Each file is what `rex --autostart=false block ls -s SESSION -w WINDOW --json` prints for one window. The tests look for the label `worker-t1`.

- `block-ls-one-labelled.json` holds one block labelled `worker-t1`.
- `block-ls-one-unlabelled.json` holds one block with Rex's default label `shell`, as a window that an older `start` opened.
- `block-ls-three-labelled.json` holds three blocks, and the second one is labelled `worker-t1`.
- `block-ls-three-unlabelled.json` holds three blocks, and none is labelled `worker-t1`.
- `block-ls-missing-window.txt` is the error for a window that does not exist. Rex exits 3.
- `block-ls-missing-session.txt` is the error for a session that does not exist. Rex exits 3.

The files follow the shape and the error text that the lead's probe saw from Rex on the operator's machine, with the ids replaced. The worker sandbox cannot reach the Rex socket, so no reply was captured from a live server here.
