## Commit shape

This applies to a task with a repo. Aim for one logical change in each commit, in its final form, with a message that describes that form. Commit layout alone fails no review, so never spend an extra round on it.

- Shape the branch as a stack of commits that a reviewer can read step by step. Make no commit too small to stand alone, and no single huge commit.
- Each commit is a whole, working step, and the repo's checks pass at each commit.
- Put a fix for code that the branch added into the commit that added it. Run `git commit --fixup=<sha>`. Then run `git rebase --autosquash -i <base>`. Run the rebase as a command of its own, with no variable in front and no `-c` setting. The shell already sets the editor, and the permission check denies a git command that sets one. Keep the `-i`, because git before 2.44 folds nothing without it. After a conflict, run `git rebase --continue` the same way.
- A repo's own rule wins where it differs. In a comment task, once a human review has started, add `fixup!` commits instead, as the repo's rules say.
- After you rewrite commits that are already pushed, push with `--force-with-lease` as sfy's push note allows. Never force a push without a lease.
