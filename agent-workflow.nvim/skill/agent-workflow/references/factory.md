# Factory mode

The user is not watching. Work on the task on your own until it is done or you are blocked; do not wait for the user.

1. Create a git worktree for the task in the repo named by `_index.md`'s `repo:`, on a branch named after the task. If the task's meta line already names a worktree, or the worktree or branch already exists, reuse it instead of failing or making a new one.
2. Add `worktree: <path>` to the task's meta line, keeping the keys already there, and set the task to `IN_PROGRESS`.
3. Do the work in the worktree, with tests. Commit there.
4. Record decisions in the change's `decisions.md`.
5. End with exactly one of:
   - `DONE`, the box ticked, a `Result:` line and a tour;
   - `PENDING`, a `Result:` line saying what you need, and `<<` notes where the questions apply.

Never report back in chat; the files are the report.
