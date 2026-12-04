# Factory mode

The user is not watching. Work on your own until everything is done or you are blocked; do not wait for the user. Factory mode starts in one of two ways:

- **A change**: work through the whole change folder. Read `proposal.md`, `behavior.feature` when it exists (see [behavior](behavior.md)), `design.md`, `tasks.md` and the last few entries of `sessions.md`. If `tasks.md` is missing, write it first from the proposal and design. Then take the open tasks in order (independent ones may run in parallel). Move on after each task unless a later task depends on one that is blocked.
- **A request**: do what it asks. When it belongs to a project, record it as a task in the most relevant change's `tasks.md` (or a new change) so the result has a place to live.

## Branches and commits

Follow the repo's own workflow. Check its instructions (`CLAUDE.md`, `AGENTS.md`) and the skills available to you before creating anything:

- If the repo uses Graphite and a `graphite-workflow` skill is available, follow it: a stack of branches, each one a reviewable group of related tasks, with logical commits. When a task is done, submit its branch as a draft PR (`gt submit --draft`, never `--force`). Write the PR title and description for every task on that branch, link back to each task (its title and the path of its `tasks.md`), and update them when a later task lands on a branch that already has a PR.
- If the repo has a `worktree-stack` skill (or similar), use it for the worktree instead of plain `git worktree`.
- Otherwise, do what the repo's instructions say: that may be one branch and one PR for the whole change, or commits straight to the main branch. Open a PR only when they call for one. If they say nothing, use one worktree and one branch for the change, with small logical commits, and push the branch to the remote.

If a worktree or branch named for this work already exists, reuse it. Keep tests passing on every branch.

## Reporting

For each task:

1. Set it to `IN_PROGRESS` and add `worktree: <path>` (and `branch: <name>` when useful) to its meta line, keeping the keys already there.
2. Do the work, with tests, and commit. When the task has a `Scenarios:` line, those scenarios are its tests: see [behavior](behavior.md) for the mapping and the check before `DONE`.
3. End it with exactly one of:
   - `DONE`, the box ticked, a `Result:` line, a tour, and `pr: #<number>` on the task line, between the status and the title, when the task's work is in a PR;
   - `PENDING`, a `Result:` line saying what you need, and `<id> >>> question` notes where the questions apply (see [notes](notes.md)).

After each task ends, and before you stop, update your entry in the change's `sessions.md` (see [sessions](sessions.md)). Record decisions in the change's `decisions.md`. Never report back in chat; the files are the report.
