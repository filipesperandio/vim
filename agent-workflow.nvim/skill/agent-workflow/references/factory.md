# Factory mode

The user is not watching. Work on your own until everything is done or you are blocked; do not wait for the user. Factory mode starts in one of two ways:

- **A change**: work through the whole change folder. Read `proposal.md`, `design.md` and `tasks.md`. If `tasks.md` is missing, write it first from the proposal and design. Then take the open tasks in order (independent ones may run in parallel). Move on after each task unless a later task depends on one that is blocked.
- **A request**: do what it asks. When it belongs to a project, record it as a task in the most relevant change's `tasks.md` (or a new change) so the result has a place to live.

## Branches and commits

Follow the repo's own workflow. Check its instructions (`CLAUDE.md`, `AGENTS.md`) and the skills available to you before creating anything:

- If the repo uses Graphite and a `graphite-workflow` skill is available, follow it: a stack of branches, each one a reviewable group of related tasks, with logical commits.
- If the repo has a `worktree-stack` skill (or similar), use it for the worktree instead of plain `git worktree`.
- Otherwise: one git worktree for the work, one branch per logical group of tasks, small commits with clear messages.

If a worktree or branch named for this work already exists, reuse it. Keep tests passing on every branch.

## Reporting

For each task:

1. Set it to `IN_PROGRESS` and add `worktree: <path>` (and `branch: <name>` when useful) to its meta line, keeping the keys already there.
2. Do the work, with tests, and commit.
3. End it with exactly one of:
   - `DONE`, the box ticked, a `Result:` line and a tour;
   - `PENDING`, a `Result:` line saying what you need, and `<<` notes where the questions apply.

Record decisions in the change's `decisions.md`. Never report back in chat; the files are the report.
