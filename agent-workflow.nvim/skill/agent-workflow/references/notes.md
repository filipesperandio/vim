# Notes

- `>> text` is the user's note; `<< text` is the agent asking back. Each sits on its own line, inside a comment in code (`# >> Why three retries?`).
- A note applies where it sits. There is no target prefix.
- To resolve a note: edit the files it asks for. When it settles a choice, add an entry to the change's `decisions.md` (decision, reason, rejected options). When it corrects the agent, add one to `corrections.md` ("don't do X, do Y", and why). Then delete the note.
- Never answer a note in chat or by writing a reply under it. A file never keeps a conversation.
- When the agent needs the user, it writes a `<<` line where the question applies and sets the task to `PENDING`.
