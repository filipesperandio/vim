# Tours

A tour walks the user through a task's PR in reading order. Write it inside the task, under the `Result:` line, indented like the task's other lines, with a heading that names the PR (`### PR #<number> tour`; `### Tour` when there is no PR):

```
- [x] DONE Add retry to webhook sender
  pr: #8623 · mode: factory · agent: claude · session: 3f2a9c1e
  Result: Retries three times with backoff.

  ### PR #8623 tour

  1. [sender.rb:42](../../app/sender.rb#L42)
     Retry wraps the HTTP call

  2. [sender_spec.rb:10-18](../../spec/sender_spec.rb#L10-L18)
     Covers the backoff
```

- Links are relative to the `tasks.md` folder, with `#L<line>` or `#L<from>-L<to>` anchors.
- Put the link alone on the entry's line and the note on the indented line under it; leave an empty line between entries. One short note per entry. Order by how to read the change, not by file name.
- One tour per task. When the work changes, replace the tour instead of adding a second one.
- Do not write top-level `## Tour: <task title>` sections; older files may have them, and the plugin still reads them.
