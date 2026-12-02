# Tours

A tour walks the user through a change in reading order. Write it in `tasks.md`, below the task, with a heading that repeats the task title exactly:

```
## Tour: Add retry to webhook sender

1. [sender.rb:42](../../app/sender.rb#L42)
   Retry wraps the HTTP call

2. [sender_spec.rb:10-18](../../spec/sender_spec.rb#L10-L18)
   Covers the backoff
```

- Links are relative to the `tasks.md` folder, with `#L<line>` or `#L<from>-L<to>` anchors.
- Put the link alone on the entry's line and the note on the indented line under it; leave an empty line between entries. One short note per entry. Order by how to read the change, not by file name.
- A later tour for the same task replaces the earlier one (the plugin loads the last match).
