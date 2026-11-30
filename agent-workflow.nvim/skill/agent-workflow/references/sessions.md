# Session log

Each change keeps `sessions.md`: one short entry per agent session, so a later agent (or the user, days later) knows what happened without reading transcripts.

```
# Sessions: <change>

## 2026-11-30 · factory · claude-12 · session 3f2a9c1e
- Did: retry with backoff in the webhook sender; tasks 2 and 3 done.
- Left: task 4 is PENDING on the queue name.
- Learned: the sandbox API returns 502 on the first call after idle.
```

- **Heading:** date, mode (`pair` or `factory`), your id from the notes reference (`claude-12`), and your session id when your agent exposes one (`$CLAUDE_CODE_SESSION_ID` for Claude); otherwise leave the session part out. The session id lets the user resume you or open your transcript.
- **Body:** at most five bullets, starting with `Did:`, `Left:` or `Learned:`. Write only what the other files do not already say: link to `decisions.md`, `corrections.md` and tours instead of repeating them.
- **One entry per session.** Add yours at the bottom the first time; after that, update it in place.
- **When:** in factory mode, each time a task ends `DONE` or `PENDING`, and before you stop. In pair mode, each time you stop for the user.
- **At the start of a session,** read the last few entries before you plan. Open an old transcript only when an entry points to something you need.
- Create the file with the `# Sessions: <change>` heading when it is missing. Never paste transcripts or tool output into it.
