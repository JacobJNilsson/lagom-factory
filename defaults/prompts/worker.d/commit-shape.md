## Commit shape

This applies to a task with a repo. Aim for one logical change in each commit, in its final form, with a message that describes that form. Commit layout alone fails no review, so never spend an extra round on it.

- Shape the branch as a stack of commits that a reviewer can read step by step. Make no commit too small to stand alone, and no single huge commit.
- Each commit is a whole, working step, and the repo's checks pass at each commit.
- Put a fix for code that the branch added into the commit that added it. Run `git commit --fixup=<sha>`. Then run `GIT_SEQUENCE_EDITOR=true git rebase --autosquash -i <base>`.
- A repo's own rule wins where it differs. In a comment task, once a human review has started, add `fixup!` commits instead, as the repo's rules say.
- After you rewrite commits that are already pushed, push with `--force-with-lease` as sfy's push note allows. Never force a push without a lease.
