# Notes

- `>> text` is the user's note. `<id> >>> text` is an agent asking, like a loud shell prompt (`claude-12 >>> Keep three retries?`); the user jumps between questions by searching `>>>`. Each sits on its own line, inside a comment in code (`# >> Why three retries?`).
- Your id is your agent name (`claude` or `codex`), a hyphen, and your pane: `$TMUX_PANE` without the `%` when it is set, otherwise the last 6 characters of `$REX_BLOCK`, otherwise `local`. Check the variables once with the shell; the plugin uses the id to send the user's answer back to you.
- Older files may hold `<< text`: an agent question without an id. Treat it the same way.
- A note applies where it sits. There is no target prefix.
- To resolve a note: edit the files it asks for. When it settles a choice, add an entry to the change's `decisions.md` (decision, reason, rejected options). When it corrects the agent, add one to `corrections.md` ("don't do X, do Y", and why). Then delete the note.
- Never answer a note in chat or by writing a reply under it. A file never keeps a conversation.
- When the agent needs the user, it writes an `<id> >>> question` line where the question applies and sets the task to `PENDING`.
- The user answers with a `>>` line right under the question. When you get the answer, apply it, delete both lines, and carry on with the task (back to `IN_PROGRESS`).
