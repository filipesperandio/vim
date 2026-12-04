---
name: agent-workflow
description: File-driven agent workflow used with the agent-workflow.nvim plugin. Use when working in a project folder with `_index.md` and `changes/*/tasks.md`, when a file has `>>` notes to resolve, when asked to pair on or work on a task from tasks.md, or when asked to turn a folder of loose notes (a todo file, a tech brief) into an agent-workflow project.
---

# Agent workflow

The user drives agents from markdown files in Neovim instead of a chat. The files are the interface: the user leaves notes and flags tasks; the agent answers by changing the files. Never put results, questions or progress in chat when a file can hold them.

## Project folder

```
<project>/
  _index.md            frontmatter: repo: (where code changes happen), branches:
  specs/               what the system does now, merged in from finished changes
  changes/<change>/
    proposal.md        what and why; written with the user
    behavior.feature   optional: agreed behavior as Gherkin scenarios
    design.md          how: approach, components, trade-offs
    tasks.md           small steps with status
    decisions.md       decision, reason, rejected options
    corrections.md     "don't do X, do Y" and why
    sessions.md        one short entry per agent session
  tech-brief.md        only when the user asks; a proposal for team review
```

- Find the project for the current branch by its `_index.md` `branches:` list.
- Code changes happen in the `repo:` repo, not in the project folder. The project folder may be its own git repo.
- Files link to each other with relative markdown links, never absolute paths.
- Give the markdown room: one empty line between paragraphs, list items, headings, tasks and note blocks, so the user can glance at a change. This applies to every file you write or edit, proposals and replies included.
- When a change is done, merge what it built into `specs/`.

## Rules for each part

Read the reference for the part you touch:

- Task lines, statuses and the meta line: [references/tasks.md](references/tasks.md)
- `>>` notes (instructions, or questions ending in `?`) and `<id> >>>` questions and answers: [references/notes.md](references/notes.md)
- Behavior files, and how their scenarios map to tests: [references/behavior.md](references/behavior.md)
- Tours: [references/tour.md](references/tour.md)
- Pair mode, when the user guides each step: [references/pair.md](references/pair.md)
- Factory mode, when the agent works on its own: [references/factory.md](references/factory.md)
- The session log, read at the start and kept up to date: [references/sessions.md](references/sessions.md)

Templates for new files are in [templates/](templates/) (`{{name}}` and `{{repo}}` are placeholders).

## Optional: lint what you write

If the `vale` command exists, lint the markdown you wrote before you finish: `vale --config <plugin>/vale/.vale.ini <files>`, where `<plugin>` is the agent-workflow.nvim folder that holds this skill (two folders above this file's real path). Fix errors and warnings; suggestions are optional. If `vale` or that config is missing, skip this step; nothing else depends on it.

## Turn a loose folder into a project

Use this when the user points at a folder that holds ideas in no fixed shape: a todo list, a tech brief, meeting notes, a ticket dump.

1. **Read everything first.** List every file and read it. Note what each holds: goals, technical details, decisions, open questions, task lists, links.
2. **Find the changes.** A change is one piece of work that ships on its own. Most folders hold one. Name each change in kebab case after what it delivers. Work that is already shipped belongs in `specs/`, not in a change.
3. **Write `_index.md`** from the template. Set `repo:` to the repo the code changes go into (from links, paths or the user; ask with an `<id> >>>` question if unclear) and `branches:` to known branches. Add a short summary and relative links to each change and to any file kept at the root.
4. **Write each change folder:**
   - `proposal.md`: why and what, from the problem statements and goals. Keep the user's own words where they work.
   - `behavior.feature`: only when the sources already state behavior as scenarios or acceptance criteria.
   - `design.md`: technical content (approach, components, trade-offs, findings). Leave it out when there is none yet.
   - `tasks.md`: one checkbox per concrete step, small enough to review alone. Items already done become `DONE` with the box ticked. Leave other tasks with no status word; the user flags them with `START`.
   - `decisions.md`: every decision already made, dated when the source has a date, with reasons and rejected options when known.
   - `corrections.md`: only when the source records corrections to an agent.
5. **Keep the review documents.** A tech brief stays at the root as `tech-brief.md`; it is the team-review document, not a working file. Link it from `_index.md`.
6. **Never lose content.** Move a source file into the new structure only when every part of it is placed; otherwise keep it and link it from `_index.md`. In a git folder, use `git mv` so history follows. Do not delete anything the user wrote.
7. **Ask in the files.** Where the source is ambiguous or contradicts itself, write an `<id> >>>` question at that spot instead of guessing.
8. **Report in `_index.md`.** End with a short list of what moved where and which `<id> >>>` questions are open. In chat, give only the path.

When a file or folder already exists, use it: fill in what is missing and never fail or overwrite because something is already there.

Do not invent tasks, decisions or requirements the sources do not support. Short and plain beats complete.
