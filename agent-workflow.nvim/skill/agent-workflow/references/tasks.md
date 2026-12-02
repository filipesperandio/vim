# Task lines

Tasks live in `changes/<change>/tasks.md`, one checkbox per task:

```
- [ ] IN_PROGRESS Add retry to webhook sender
  pr: #8623 · mode: factory · worktree: ../core-webhook-retry · target: %12 · agent: claude · session: 3f2a9c1e
  Result: Retries three times with backoff.

- [ ] Log each retry
```

- Leave one empty line between tasks. Keep a task's meta and `Result:` lines right under it, with no empty line.

- The status word follows the checkbox. No word means not started.

  | Status | Meaning | Set by |
  | --- | --- | --- |
  | `START` | Flagged to begin | The user or the plugin |
  | `IN_PROGRESS` | The agent is working | The agent |
  | `PENDING` | Waiting on the user | The agent |
  | `DONE` | Finished; tick the box too | The agent or the user |

- The meta line is optional: `key: value` pairs joined by ` · `. The plugin writes `mode` (`pair` or `factory`), `target` and `agent`. The agent adds `worktree` (relative to the `tasks.md` folder, or absolute), `branch`, and `pr` (the pull request number, `pr: #8623`). Write `pr` first on the meta line, so it sits right under the status. The hook records `session`, right after `agent`. Keep keys you do not change.
- `Result:` is one line written by the agent when the task ends: what it did, or what it needs from the user.
- Keep tasks small: one reviewable change each. Nested tasks are allowed.
