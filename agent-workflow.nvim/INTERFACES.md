# agent-workflow.nvim interfaces

The contract every module is built against. `design.md` in `~/tremendous/projects/agent-workflow/changes/nvim-plugin/` is the behavior spec; this file fixes names, arguments, return values and data shapes so modules can be written in parallel. When a module needs something this file does not define, add it here in the same commit.

Conventions:

- Lines and columns are 1-based everywhere (convert at the `nvim_buf_*` boundary).
- Paths are absolute, normalized with `vim.fs.normalize`, unless a field says otherwise.
- Pure functions take data and return data; only functions marked **(effect)** touch buffers, files, windows or processes.
- Errors are raised with `error('<module>: <message>', 0)`. Actions catch them and show them with `vim.notify(msg, vim.log.levels.ERROR)`.
- No external Lua dependencies. Neovim 0.12 APIs only (`vim.system`, `vim.uv`, `vim.fs`).

## Shared data shapes

### Task

Parsed from a `tasks.md` line and its indented children.

```
- [ ] IN_PROGRESS pr: #8623 Add retry to webhook sender
  mode: factory · worktree: ../core-webhook-retry · target: %12 · agent: claude · session: 3f2a9c1e
  Result: Retries three times with backoff.
```

```lua
---@class Task
{
  index = 3,                 -- ordinal among the tasks in the file, 1-based ("task N" in prompts)
  line = 12,                 -- line of "- [ ] ..."
  last_line = 14,            -- last line of the task block
  indent = '',               -- whitespace before "-"
  checked = false,           -- "[x]" or "[X]"
  status = 'IN_PROGRESS',    -- 'START' | 'IN_PROGRESS' | 'PENDING' | 'DONE' | nil (not started)
  title = 'Add retry to webhook sender',
  meta = { pr = '#8623', mode = 'factory', worktree = '../core-webhook-retry', target = '%12', agent = 'claude', session = '3f2a9c1e' },  -- pr comes from the task line
  meta_keys = { 'mode', 'worktree', 'target', 'agent', 'session' },  -- meta line keys, order as written
  meta_line = 13,            -- nil when absent
  result = 'Retries three times with backoff.',  -- nil when absent
  result_line = 14,          -- nil when absent
}
```

Rules:

- Task line: `^(%s*)[-*] %[([ xX])%] (.*)$`. The first word of the rest is the status when it is one of the four status words; the remainder is `title`.
- Block: the task line plus the following non-blank lines indented deeper than `indent`. A blank line or a line at `indent` or shallower ends it.
- Meta line: the first child line made of `key: value` pairs joined by ` · ` (U+00B7 with a space each side), whose first key is not `Result` and with at least one known meta key (so a pair-mode line such as `What: ...` is not read as meta). A new meta line goes right under the task line; a new Result line at the end of the block. Keys match `[%w_]+`. Values are kept verbatim; `worktree` stays relative to the tasks file's directory when written relative.
- Result line: the first child line matching `^%s+Result:%s*(.*)$`.
- Known meta keys: `mode` (`pair` | `factory`), `session` (agent session id), `worktree`, `target` (terminal target id, see Agent), `agent` (`claude` | `codex`). Unknown keys are preserved.
- `checked` and `DONE` go together: the writer ticks the box when it writes `DONE` and clears it for any other status.

### Note

```lua
---@class Note
{
  path = '/abs/app/sender.rb',
  lnum = 40,
  col = 5,                  -- column of the ">>", "<id> >>>", "<id> >" or "<<" marker
  kind = 'mine',            -- 'mine' for ">>", 'agent' for "<id> >>>", "<id> >" and "<<"
  agent = nil,              -- the asking agent's id for "<id> >>>" or "<id> >" (e.g. 'claude-12')
  marker = '>>',
  text = 'Why three retries?',  -- after the marker, trimmed, comment closer (" -->", " */") removed
}
```

A note line, after leading whitespace and an optional comment leader, starts with `>> `, `<id> >>> `, `<id> > ` or `<< ` where the id is a name, a hyphen and letters or digits (the marker followed by a space, or the marker at end of line). Comment leaders: the part of the buffer's `commentstring` before `%s`, trimmed, plus the fallbacks `#`, `--`, `//`, `"`, `;`, `<!--`, `/*`, `*`. `cat <<EOF` and `a >> b` are not notes. A note with no comment leader counts in any file type. `collect` re-checks hits with the fallback leaders only, so an unusual leader (LaTeX `%`) is missed there but found by `at`.

### Tour

```
- [x] DONE pr: #8623 Add retry to webhook sender
  mode: factory · agent: claude · session: 3f2a9c1e
  Result: Retries three times with backoff.

  ### PR #8623 tour

  1. [sender.rb:42](../../app/sender.rb#L42)
     Retry wraps the HTTP call

  2. [sender_spec.rb:10-18](../../spec/sender_spec.rb#L10-L18)
     Covers the backoff
```

```lua
---@class Tour
{
  title = 'PR #8623 tour',  -- the task title for an older `## Tour: <task title>` heading
  heading = 'PR #8623 tour', -- heading text, used as the quickfix title
  line = 5,                 -- heading line
  steps = {
    { path = '/abs/app/sender.rb', lnum = 42, end_lnum = nil, label = 'sender.rb:42', text = 'Retry wraps the HTTP call' },
  },
}
```

A tour is a heading whose text ends in `tour` (case-insensitive), or an older `Tour: <task title>` heading, followed by list items (`-`, `*` or `1.`) each starting with a markdown link; a note may continue on the indented lines under its link, and a paragraph may come before the first step. A link without `#L<n>` gets `lnum = 1`. `#L10-L18` and `#L10-18` both give `end_lnum = 18`. The tour ends at the next heading, the next task, or a non-list paragraph at the left margin after the first step.

### Agent

```lua
---@class Agent
{
  terminal = 'tmux',        -- 'tmux' | 'rex'
  id = '%12',               -- target id: tmux pane id ("%12") or Rex block id
  kind = 'claude',          -- 'claude' | 'codex'
  command = 'claude',       -- process name as the terminal reports it
}
```

`list_agents()` returns agents in layout order, so "the last Claude" is the last `claude` entry.

### Project

```lua
---@class Project
{
  root = '/Users/me/tremendous/projects',   -- the projects folder
  dir = '/Users/me/tremendous/projects/agent-workflow',
  name = 'agent-workflow',
  index = { repo = '/Users/me/tremendous/monorepo', branches = { 'main' } },  -- repo nil when absent
}
```

`_index.md` frontmatter as written by `render_index`:

```
---
repo: ~/tremendous/monorepo
branches:
  - main
---
# agent-workflow
```

`repo` is written with `~` for `$HOME` and expanded to an absolute path when read. When the projects folder is inside the repo, `repo:` is omitted and `read_index` returns `repo` as that repo's top level.

### Change

```lua
{ name = 'nvim-plugin', dir = '<project>/changes/nvim-plugin', tasks_path = '<project>/changes/nvim-plugin/tasks.md' }
```

### Context

Built by `actions.context()` for the current buffer and cursor. Fields are nil when they do not apply.

```lua
{
  bufnr = 4, winid = 1000, tabpage = 1,
  path = '/abs/current/file', lnum = 12,
  project = Project,        -- nil outside a project
  tasks_path = '/abs/.../tasks.md',  -- when the buffer is a tasks.md
  task = Task,              -- task whose block contains the cursor
  adapter = Adapter,        -- terminal.detect(); nil when not in tmux or Rex
}
```

### Quickfix item

Every `to_quickfix`/`open_items` returns items for `vim.fn.setqflist`: `{ filename, lnum, col, end_lnum?, text }`.

## Command runner

Every module that runs a process takes a runner instead of calling `vim.system` directly. Tests pass a fake; production passes `require('agent_workflow.runner').default`.

```lua
---@class Runner
runner.run(cmd, opts) -> { code = integer, stdout = string, stderr = string }
  -- cmd: string[] (argv, no shell); opts: { stdin?: string, cwd?: string, env?: table<string,string> }
  -- synchronous
runner.stream(cmd, on_line, on_exit) -> { stop = fun() }
  -- on_line(line: string) per stdout line, on_exit(code: integer); both on the main loop (vim.schedule)
```

`tests/fake_runner.lua`:

```lua
local fake = require('fake_runner').new({
  { { 'tmux', 'list-panes' }, { stdout = '%1 0 zsh\n%2 1 claude\n' } },  -- argv prefix -> result
})
fake.run(cmd, opts)      -- first matching prefix wins; unmatched calls return { code = 0, stdout = '', stderr = '' }
fake.calls               -- { { cmd = argv, opts = opts }, ... } in call order
fake.stream(cmd, on_line, on_exit)  -- records into fake.streams; tests drive it with fake.streams[i].on_line('...')
fake.streams[i].stopped  -- true after stop()
```

## Terminal adapters

`lua/agent_workflow/terminal/{tmux,rex}.lua`, both `M.new(runner, opts) -> Adapter` (`opts` optional). Functions are plain fields (call with `.`, not `:`) closed over `runner`.

```lua
---@class Adapter
adapter.name                       -- 'tmux' | 'rex'
adapter.supports                   -- { status = boolean, events = boolean }; tmux false/false, rex true/true
adapter.list_agents() -> Agent[]   -- agents in the current tmux window / Rex tab, layout order
adapter.split(cwd, cmd, opts) -> Agent
  -- cwd: string; cmd: string[] argv; opts: { env?: table<string,string> }
  -- opens a split next to Neovim running cmd in cwd, returns the new target (kind from agent.kind_of(cmd[1]))
adapter.send(target, text, opts) -> nil
  -- target: Agent.id; text: string, may be multi-line; opts: { submit?: boolean = true } presses Enter after the text
adapter.focus(target) -> nil
adapter.status(target) -> 'working' | 'idle' | 'blocked' | 'error' | nil   -- nil when unsupported or unknown
adapter.events(on_event) -> { stop = fun() } | nil                         -- nil when unsupported
  -- on_event({ target = id, state = 'working'|'idle'|'blocked'|'error', raw = table })
```

Failures (non-zero exit) raise `error('tmux: <stderr>', 0)` / `error('rex: <stderr>', 0)`.

tmux, following `shared/tmux-ai.vim`:

- list: `tmux list-panes -F '#{pane_id} #{pane_index} #{pane_current_command}'`. `claude` or a version string (`^%d+%.%d+%.%d+$`, Claude's process title) is Claude; `codex` is Codex; anything else is not an agent.
- split: `tmux split-window -h -P -F '#{pane_id}' -c <cwd> [-e K=V ...] -- <cmd...>`.
- send: single line `tmux send-keys -t <id> -l -- <text>`; multi-line `tmux load-buffer -` (stdin = text) then `tmux paste-buffer -p -d -t <id>`; then `tmux send-keys -t <id> Enter` when submitting.
- focus: `tmux select-pane -t <id>`.
- Integration tests use `tmux -L agent-workflow-test` only, and kill it after (`tmux -L agent-workflow-test kill-server`). For that, `M.new(runner, { socket = 'agent-workflow-test' })` prefixes every tmux call with `-L <socket>`.

Rex (verify every verb with `rex <cmd> --help` and `rex skill show` before relying on it):

- Every call adds `-s $REX_SESSION` when it is set. `M.new(runner, { env = table })` reads `REX_SESSION`/`REX_BLOCK` from `env` (default `vim.env`).
- list: `rex block ls --json` scoped to the window of `$REX_BLOCK`, in listing order; kind from each block's process (`rex block call -b <id> process`).
- split: `rex split -b $REX_BLOCK --cwd <cwd> -- <cmd...>` (env through `env K=V` prefix if Rex has no env flag); the new block id from its output.
- send: single line `rex send -b <id> -- <text>`; multi-line as a paste event, `rex api call block.event -` with `{ block_id, event = { type = 'paste', payload = { text } } }` on stdin (a newline in `rex send` would press Enter); then `rex send-key -b <id> enter` when submitting.
- focus: `rex focus <id>`.
- status: `rex block call -b <id> program_status`, mapped onto the four states.
- events: `runner.stream({ 'rex', 'events', '-s', $REX_SESSION, '--json' }, ...)` (block events only arrive on a session-scoped stream), one JSON object per line, mapped onto `{ target, state, raw }`; lines that are not about a block are dropped.

## Modules

### `agent_workflow` (init.lua)

```lua
setup(opts) -> config        -- (effect) merges opts over defaults, registers keymaps (when config.keymaps),
                             -- the BufRead autocmd that calls notify.watch_tasks for */changes/*/tasks.md (when config.notify)
                             -- and, inside Rex, notify.follow_rex(adapter, notify.known_targets)
config() -> config
run(subcommand, ...) -> nil  -- (effect) dispatches to actions[subcommand], reporting errors with vim.notify
subcommands() -> string[]
statusline() -> string       -- status.statusline()
keys                         -- { { '<suffix>', '<subcommand>' }, ... }; mapped as '<leader>a' .. suffix
```

Config: `{ agent = 'claude' | 'codex', ultra_code = false, keymaps = true, notify = true }`.

### `plugin/agent_workflow.lua`

Registers `:AgentWorkflow <subcommand> [args]`, completing the subcommand names, dispatching to `actions[<subcommand>](...)` inside `pcall` and reporting errors with `vim.notify`. Subcommands (key in parentheses):

`project` (,ap) `pair` (,aa) `factory` (,af) `factory_ask` (,aF) `note` (,an) `resolve` (,ar) `resolve_file` (,aR) `notes` (,aq) `tour` (,at) `open` (,ao) `worktree` (,aw) `status` (,as) `pin [target]` (,aP)

### `agent_workflow.runner`

`default` — the production `Runner` (implemented).

### `agent_workflow.project`

```lua
find_root(start_dir, home) -> path, exists            -- pure over the file system (reads only)
  -- first <dir>/projects walking up from start_dir, checking start_dir itself and home inclusive;
  -- stops at home, or at / when start_dir is outside home; falls back to home .. '/projects' with exists = false
create_root(path, runner) -> nil                      -- (effect) mkdir -p; `git init` when path is not inside a git repo
find(path) -> Project | nil                           -- nearest ancestor (or path itself) holding _index.md
read_index(dir) -> { repo = string|nil, branches = string[] }
render_index(index, name) -> string[]                 -- lines of _index.md
scaffold(root, name, opts) -> Project & { entry }     -- (effect) opts: { repo?: string, branch?: string }; reuses an existing folder (adds _index.md only when missing); entry = file to open
recent(root, limit) -> string[]                      -- names of projects with _index.md, newest file change first
has_index(root, name) -> boolean
  -- writes <root>/<name>/_index.md and changes/<name>/proposal.md ("# Proposal: <name>" plus Why / What changes / Out of scope headings);
  -- errors when <root>/<name> exists
repo_of(dir, runner) -> string | nil                  -- git rev-parse --show-toplevel
branch_of(dir, runner) -> string | nil                -- git branch --show-current
changes(project) -> Change[]                          -- every changes/*/ directory, sorted by name
```

### `agent_workflow.tasks`

```lua
STATUSES = { 'START', 'IN_PROGRESS', 'PENDING', 'DONE' }
parse_line(line) -> { indent, checked, status, title } | nil
parse(lines) -> Task[]
at(tasks, lnum) -> Task | nil                         -- task whose block contains lnum
within(lines, tasks, lnum) -> Task | nil              -- like at, through tasks.extent (notes and tours under the task)
extent(lines, task) -> integer                        -- last line indented under the task, past empty lines (notes, tours)
block_end(lines, from, belongs) -> integer           -- last line from `from` on where belongs(line), stepping over empty lines
find(tasks, query) -> Task | nil                      -- query: { title?, session?, target? }; all given fields must match
render(task) -> string[]                              -- task line, then meta line and Result line when present
update(lines, task, changes) -> new_lines, new_task   -- pure; copies lines
  -- changes: { status?: string|false, meta?: table<string, string|false>, result?: string|false }
  -- status false clears the word; meta merges, false removes a key (meta line dropped when empty), new keys append
read(path) -> Task[]                                   -- file contents (buffer contents when loaded and modified)
update_file(path, task_line, changes) -> Task         -- (effect) writes the loaded buffer and saves it, or the file when not loaded
update_buffer(bufnr, task_line, changes) -> Task      -- (effect) rewrites only the task's block lines
```

### `agent_workflow.notes`

```lua
parse(lines, path, commentstring) -> Note[]
at(bufnr, lnum) -> Note | nil
note_line(indent, commentstring) -> line, col         -- e.g. ('  ', '# %s') -> '  # >> ', 8 (cursor col after the marker)
open(bufnr, winid) -> lnum                            -- (effect) inserts note_line below the cursor with the cursor line's indent, starts insert
collect(dirs, runner) -> Note[]                       -- rg --vimgrep over dirs (respects .gitignore), each hit re-checked with parse
to_quickfix(notes) -> item[]                          -- text = marker .. ' ' .. text
```

### `agent_workflow.tour`

```lua
parse(lines, base_dir) -> Tour[]                      -- link paths resolved against base_dir
for_task(tours, task, lines?) -> Tour | nil           -- last tour inside the task's lines (tasks.extent); else last whose title equals task.title
to_quickfix(tour) -> item[]                           -- text = step.text
```

`,at` parses the task's `tasks.md`.

### `agent_workflow.agent`

```lua
kind_of(command) -> 'claude' | 'codex' | nil
pick(agents, opts) -> Agent | nil                     -- last claude, else last codex; opts: { exclude?: table<id, true> }
factory_targets(tasks) -> table<id, true>             -- meta.target of tasks with meta.mode == 'factory'
pinned(tabpage) -> id | nil                           -- tab-local, t:agent_workflow_target
pin(target, tabpage) -> nil
unpin(tabpage) -> nil
command(kind, opts) -> string[]                       -- opts: { resume?: session_id, prompt?: string }
  -- claude: { 'claude' } | { 'claude', '--resume', id }; codex: { 'codex' } | { 'codex', 'resume', id };
  -- prompt is appended as the last argument, so a new agent starts on it without keys typed into a starting process
spawn(adapter, opts) -> Agent                         -- (effect) opts: { cwd, kind, resume?, prompt? };
  -- splits with env AGENT_WORKFLOW_NVIM = vim.v.servername so the hook script can reach this Neovim
for_pair(ctx, opts) -> Agent, spawned                 -- (effect) pinned agent if still listed, else pick() excluding
  -- factory_targets of the project's tasks, else spawn claude in project.index.repo (or project.dir) with opts.prompt and pin it;
  -- spawned is true when the prompt already went in on the command line
for_factory(ctx, opts) -> Agent                       -- (effect) always spawns; opts: { kind, cwd, prompt? }
send(adapter, agent, text) -> nil                     -- (effect) adapter.send(agent.id, text, { submit = true })
```

### `agent_workflow.prompts`

Pure string builders. Messages are short and point at files.

```lua
skill_prefix(kind) -> string                                 -- '/agent-workflow ' (claude) or '$agent-workflow ' (codex); starts every prompt
pair({ tasks_path, task, kind }) -> string
ask({ path, from, to, request, kind }) -> string             -- path:Lfrom-Lto plus the request; empty request: act on the text
factory_change({ change_dir, kind, ultra_code }) -> string   -- work through the whole change; "Use ultracode." when ultra_code and kind ~= 'codex'
factory_request({ request, path, lnum, kind, ultra_code }) -> string
resolve_note(note, kind) -> string                           -- names note.path:note.lnum
resolve_file(path, kind) -> string
```

Wording follows design.md "Prompts". Paths in prompts are absolute.

### `agent_workflow.notify`

```lua
transitions(old_tasks, new_tasks) -> { { task = Task, from = status|nil, to = status|nil } }
  -- tasks matched by title; only changed statuses are listed
watch(path, on_change) -> { stop = fun() }            -- (effect) vim.uv fs_event on the parent directory filtered by file name,
  -- debounced 200 ms; survives rename-writes without re-arming (a re-armed file watch misses writes on macOS)
watch_tasks(path) -> nil                              -- (effect) idempotent per path; on change: checktime the buffer,
  -- notify transitions to PENDING or DONE ("<title>: PENDING"), status.refresh; sets buffer-local autoread
follow_rex(adapter, known_targets) -> { stop = fun() } | nil   -- (effect) notify blocked/error for known targets;
  -- known_targets: table<id, true|label> or a function returning one (read on each event)
known_targets() -> table<id, title>                   -- targets of watched tasks not DONE
on_hook(source, raw_json, target) -> 'ok'                     -- (effect) entry point for bin/agent-workflow-hook via --remote-expr
  -- source: 'claude' | 'codex'; raw_json: the agent's payload, decoded and normalized here to
  -- { source, event = string, session_id = string|nil, message = string|nil, cwd = string|nil }
  -- Claude: hook_event_name, session_id, message, cwd; Codex: type, thread-id, last-assistant-message
  -- notifies "<task title>: <message>" when session_id matches a task's meta.session, else "<source>: <message>"
  -- target ($TMUX_PANE or $REX_BLOCK from the hook): records session_id on the last watched task not DONE whose meta.target
  -- matches, so a new factory session is tied to its task; SessionStart itself is silent
stop_all() -> nil
```

### `agent_workflow.status`

```lua
counts(tasks) -> { START = n, IN_PROGRESS = n, PENDING = n, DONE = n, NONE = n }
open_items(tasks_by_path) -> item[]                   -- tasks_by_path: table<path, Task[]>; tasks not DONE,
  -- ordered PENDING, IN_PROGRESS, START, not started, then by path and line; text = '<STATUS> <title>'
refresh(project) -> nil                               -- (effect) recomputes the cached counts for the project
statusline() -> string                                -- cached counts for the current buffer's project:
  -- 'P2 I1 S3' (PENDING, IN_PROGRESS, START), zeros omitted, '' outside a project or when all are zero
```

Statusline use: `%{v:lua.require'agent_workflow.status'.statusline()}`.

### `agent_workflow.actions`

One function per subcommand, each **(effect)**, built from the modules above. `context()` returns a Context. Actions that need an agent error with `'agent_workflow: not inside tmux or Rex'` when `ctx.adapter` is nil; actions that need a task error with `'agent_workflow: no task under the cursor'`.

| Function | Does |
| --- | --- |
| `project()` | find_root, create_root when missing, `vim.ui.input` for the name, confirm `repo:` (skipped when the project has an `_index.md` or the root is inside that repo), scaffold, `:tcd`, `:edit` the scaffold's `entry` |
| `pair(range?)` | task under cursor → `for_pair` with `prompts.pair` (sent with `agent.send` unless just spawned) → `update_file(meta mode=pair, target, agent)`; otherwise `vim.ui.input` for a request → `prompts.ask` on `range` (visual) or the paragraph under the cursor |
| `factory()` | config defaults → in a change folder: `for_factory` with `prompts.factory_change`, then every open task gets status `START`, meta `mode=factory`, `target`, `agent` (old `session` dropped) → `notify.watch_tasks`; elsewhere: `vim.ui.input` for a request → `prompts.factory_request` |
| `factory_ask()` | as `factory`, asking agent (`vim.ui.select` claude/codex) and ultra_code (yes/no) |
| `note()` | `notes.open` |
| `resolve()` | note under cursor → `prompts.resolve_note` to the asking agent; else the task's running `target`; else resume the task's `session` (new target recorded); else the pair agent |
| `resolve_file()` | send `prompts.resolve_file(path)` to the pair agent |
| `notes()` | `notes.collect({ project.dir, project.index.repo })` → quickfix, `:copen` |
| `tour()` | `tour.for_task` → quickfix, `:copen`; notify when none |
| `open()` | agent with `meta.target` listed → `adapter.focus`; else `spawn` with `resume = meta.session` in the worktree (resolved against the tasks file's dir) |
| `worktree()` | `:tcd` into the task's worktree |
| `status()` | `open_items` over every change's tasks → quickfix, `:copen` |
| `pin(target)` | with target, pin it; without, `vim.ui.select` over `adapter.list_agents()` |

### `agent_workflow.terminal`

```lua
detect(env, runner) -> Adapter | nil                  -- env defaults to vim.env, runner to runner.default;
  -- env.TMUX set -> tmux.new(runner); else env.REX_BLOCK set -> rex.new(runner); else nil
```

### `bin/agent-workflow-hook`

```
agent-workflow-hook claude          # Claude Code hook: JSON payload on stdin (session_id, hook_event_name, message, cwd)
agent-workflow-hook codex '<json>'  # Codex notify: JSON payload as the last argument (type, thread-id / session id, last-assistant-message)
```

Runs `nvim --server "$addr" --remote-expr "v:lua.require'agent_workflow.notify'.on_hook('<source>', '<json>', '<target>')"` with the raw payload, single quotes doubled; `on_hook` decodes and normalizes it. `$addr` is `$AGENT_WORKFLOW_NVIM`, else `$NVIM`; with neither, it exits silently. It always exits 0 so a hook never fails the agent. POSIX sh plus `nvim`, no `jq`.

## Tests

- `tests/run.sh [spec...]` runs every `tests/*_spec.lua` (or the given ones) in its own headless Neovim and exits non-zero on any failure. It sandboxes XDG dirs and unsets `TMUX`, `TMUX_PANE`, `NVIM` and `REX_*`, so nothing reaches real terminals.
- Spec files: `local t = require('harness')`, then `t.describe(name, fn)`, `t.it(name, fn)`, `t.before_each(fn)`, `t.eq(actual, expected, msg?)` (deep), `t.truthy(v, msg?)`, `t.falsy(v, msg?)`, `t.raises(fn, pattern?) -> err`, `t.tmpdir() -> path`.
- One spec file per module: `tests/<module>_spec.lua` (`tests/tmux_spec.lua`, `tests/rex_spec.lua` for adapters).

## merge.lua

| Function | Returns |
| --- | --- |
| `three_way(base, mine, theirs)` | Merged lines and the conflict count, through `git merge-file` (labels `mine`, `base`, `agent`). |
| `save(bufnr)` | Writes the buffer when modified and free of conflict markers; called on `InsertLeave` for tracked buffers. |
| `track(bufnr)` | Starts merging outside changes into the buffer when it is a project file; `false` otherwise. Keeps the last loaded or saved text as the base and handles `FileChangedShell` for that buffer only: reload, then apply the merge as unsaved edits, marking conflicts in `namespace`. |

## vale.lua

| Function | Returns |
| --- | --- |
| `config_path()` | Absolute path of `vale/.vale.ini`. |
| `available()` | Whether `vale` is on `PATH`. |
| `to_diagnostics(json)` | Vale JSON output as `vim.diagnostic` items; empty for broken output. |
| `lint(bufnr, opts?)` | Runs Vale on a project markdown buffer and sets diagnostics in `namespace`; `false` when Vale is missing or the file is outside a project. `opts`: `runner`, `executable`, `synced` (for tests). Syncs the style packages first when missing. |

`runner.spawn(cmd, opts, on_done)` runs a command without blocking and calls `on_done(result)` on the main loop.

## skill.lua

Paths into `skill/agent-workflow/`, the agent skill shipped with the plugin.

| Function | Returns |
| --- | --- |
| `path(relative)` | Absolute path of a file in the skill folder. |
| `reference(name)` | Path of `references/<name>.md` (`tasks`, `notes`, `tour`, `pair`, `factory`). |
| `template(name, vars)` | Lines of `templates/<name>.md` with `{{key}}` replaced from `vars`; errors on an unknown template. |

`prompts.lua` points the agent at these references instead of repeating the rules; `project.scaffold` writes `proposal.md` from `template('proposal', { name = name })`.
