# agent-workflow.nvim

Drive coding agents (Claude Code, Codex) from project files in Neovim. Tasks, notes and tours live in markdown; every action is a key under `,a` and a `:AgentWorkflow` subcommand. Agents run in the tmux window or Rex tab next to Neovim.

It cuts out the chat. Instead of a back-and-forth in the agent's window, the agent writes back into your files only what matters: a `Result:` on the task when it is done, or a `claude-12 >>>` question where it needs you to act.

[![Demo: a project from ,ap to specs/ in Rex](demo/agent-workflow-demo-rex.gif)](demo/agent-workflow-demo-rex.mp4)

The demo (93 s, Rex; click for the sharper MP4): start a project with `,ap`, pair on the behavior and tasks with `,aa`, run them in factory mode with `,af`, answer the agent's question, and wrap the change up into `specs/`. A [tmux version](demo/agent-workflow-demo.mp4) is also available.

Thanks to Erick Pintor for [efactory](https://github.com/erickpintor/efactory), which inspired this plugin.

Module contracts are in [INTERFACES.md](INTERFACES.md).

## Workflow

```mermaid
flowchart TD
    start(["#quot;,ap#quot;: start or reopen a project"]) --> write["Write proposal.md, design.md and tasks.md<br/>(ask the agent with #quot;,aa#quot; to draft them)"]
    write --> mode{"How should the agent work?"}
    mode -->|"step by step with you"| pair["#quot;,aa#quot; on a task: pair mode"]
    mode -->|"on its own"| factory["#quot;,af#quot; on a change file: factory mode<br/>open tasks become START"]
    pair --> work["Agent works: IN_PROGRESS<br/>edits merge into your open buffers"]
    factory --> work
    work --> needs{"Agent needs you?"}
    needs -->|yes| ask["Task goes PENDING<br/>agent writes claude-12 >>> question"]
    ask --> find["Notice in Neovim: #quot;,aj#quot; jumps to the agent<br/>search />>> or #quot;,aq#quot; to find questions"]
    find --> reply["#quot;,an#quot;: reply with a >> line under the question<br/>#quot;,ar#quot; sends it to the agent that asked"]
    reply --> work
    needs -->|no| done["Task DONE: Result line, tour, draft PR<br/>sessions.md updated"]
    done --> review["#quot;,at#quot; walks the tour in quickfix<br/>#quot;,as#quot; lists what is still open"]
    review --> more{"Anything to ask or change?"}
    more -->|yes| note["#quot;,an#quot;: >> note where it applies<br/>#quot;,ar#quot; or #quot;,aR#quot; sends it"]
    note --> kind{"Does the note end with ?"}
    kind -->|"no: an instruction"| work
    kind -->|"yes: a question"| answer["Agent answers below it:<br/>claude-12 >>> answer<br/>you delete the pair or follow up"]
    answer --> review
    more -->|"no, more tasks"| mode
    more -->|"no, all done"| finish([Merge the PR])
```

Start a project with `,ap` and describe the change in its files. Hand tasks to an agent in pair mode (`,aa`, you steer each step) or factory mode (`,af`, it works through the change alone). The agent talks back in the files: it asks with `claude-12 >>>` lines and marks the task `PENDING`; you answer with `>>` lines and `,ar`. Your own `>>` notes are instructions the agent carries out, or, when they end with `?`, questions it answers on the line below. Finished tasks get a `Result:` line, a tour to review with `,at`, and in factory mode a draft PR. To come back days later, reopen the project with `,ap`; `,ao` resumes a task's agent session.

## Install

Requires:

- Neovim 0.12.
- tmux or Rex, for anything that talks to an agent.
- `rg` (optional), used by `,aq` when present.

lazy.nvim:

```lua
{ dir = '~/.vim/agent-workflow.nvim', config = function() require('agent_workflow').setup() end },
```

Options (defaults shown):

```lua
require('agent_workflow').setup({
  agent = 'claude',     -- agent for ,af: 'claude' or 'codex'
  ultra_code = false,   -- ,af asks the agent to use ultracode
  keymaps = true,       -- map the <leader>a keys
  notify = true,        -- watch tasks.md files, follow Rex events
  statusline = false,   -- add the task counts to 'statusline'
  vale = true,          -- lint project markdown with Vale on open and save
  merge = true,         -- merge agent changes into unsaved edits of project files
  highlight = true,     -- light up agent questions and your replies
  fold = true,          -- fold each task and tour in tasks.md, DONE ones closed
  links = true,         -- gf follows file#L10-L20 links in project markdown
})
```

Statusline counts for the current project (`P2 I1 S3`: PENDING, IN_PROGRESS, START; empty outside a project). `statusline = true` inserts them before the ruler; or add them yourself:

```vim
set statusline+=%{v:lua.require'agent_workflow'.statusline()}
```

## Keys and commands

Keys are `<leader>a` plus a letter (`,a` with `mapleader=","`). Each one calls `:AgentWorkflow <subcommand>`.

| Key | Command | Does |
| --- | --- | --- |
| `,ap` | `project` | Start or reopen a project: picks from the 5 most recently changed projects or "New project…", which asks for the name; then `:tcd` into it. A new project gets `_index.md` (after confirming `repo:`) and `changes/<name>/proposal.md`, and opens the proposal. An existing folder keeps its files, gets `_index.md` only when missing, and opens `_index.md`. |
| `,aa` | `pair` | On a task: pair on it step by step. Anywhere else: asks for an optional instruction and sends the paragraph under the cursor (or, in visual mode, the selection) as a `file:Lx-Ly` reference; empty means "act on what it says". Reuses the pinned or last agent in the tab (Claude, then Codex, skipping factory sessions), or starts Claude in the project's `repo:` and pins it. |
| `,af` | `factory` | A fresh agent in a new split works on its own. From a change file (`proposal.md`, `design.md`, `tasks.md`, …): it works through the whole change, and every open task is marked `START` with `mode: factory`. From any other file: asks for a request. |
| `,aF` | `factory_ask` | Factory mode, asking for the agent and, for Claude, whether to use ultracode. |
| `,an` | `note` | Open a `>> ` line below the cursor in insert mode (inside a comment in code). |
| `,ar` | `resolve` | Send the note under the cursor to an agent: the one that asked the question; else, for a note inside a task, the agent running that task, or the task's recorded session resumed in a new pane; else the pair agent. |
| `,aR` | `resolve_file` | Send every note in the file to the pair agent. |
| `,aq` | `notes` | `>>` notes and agent questions in the project and its `repo:` into quickfix. |
| `,at` | `tour` | The task's tour into quickfix. |
| `,ao` | `open` | Focus the task's agent; if it is gone, resume its session (`claude --resume <id>` or `codex resume <id>`) in a split in the worktree. |
| `,aj` | `jump` | Focus the agent that sent the last notice (a hook message, or Rex reporting a factory agent blocked). |
| `,aw` | `worktree` | Open the task's worktree in a new tab, `:tcd` into it, and show the folder, so git commands such as `:GitFiles` use the coding repo. The project tab stays as it was. |
| `,as` | `status` | Tasks not `DONE` across the project into quickfix, `PENDING` first. |
| `,al` | `lint` | Lint the current project markdown file with Vale now (it also runs on open and save). |
| `,aP` | `pin [target]` | Pin the agent for this tab: the given pane or block id, or pick one from a list. |

In factory mode the agent follows the repo's own git setup, checked in this order:

- **Worktrees:** if the repo has a worktree skill (such as `worktree-stack`), the agent uses it instead of plain `git worktree`, so the repo's own setup (ports, databases, env files) comes with it.
- **Graphite:** with a `graphite-workflow` skill, it builds a stack of branches and opens a draft PR as each task is done, linking back to the task.
- **Repo instructions:** otherwise it follows `AGENTS.md` or `CLAUDE.md`, whether that means one PR for the change or commits straight to main.
- **No guidance:** one worktree and one branch for the change, small commits, pushed to the remote.

Every prompt starts with `/agent-workflow` (Claude) or `$agent-workflow` (Codex) so the agent loads the skill first. The pair, factory and resolve keys work only inside tmux or Rex. When tmux runs inside Rex, the tmux window wins. A newly started agent gets its first prompt on the command line; a running one gets it typed in.

Each command that starts an agent or sends it a prompt confirms with a green note in the command line, such as `agent_workflow: sent to claude-12`, that clears after 5 seconds (highlight group `AgentWorkflowOk`).

## Project folder

```
projects/<project>/
  _index.md            frontmatter: repo:, branches:
  specs/
  changes/<change>/
    proposal.md  design.md  tasks.md  decisions.md  corrections.md  sessions.md
    behavior.feature     optional
```

`behavior.feature` holds the behavior you agreed to, as Gherkin scenarios. Ask the agent to draft it with `,aa`, and review it before `,af`, which approves it. Tasks name the scenarios they deliver on a `Scenarios:` line. The agent writes them as nested blocks in the repo's own test library (RSpec, Vitest), without Cucumber, and marks a task `DONE` only when its scenarios pass. The rules are in [behavior.md](skill/agent-workflow/references/behavior.md).

`sessions.md` is the session log: each agent keeps one short entry (date, mode, its id, its session id; what it did, what is left, what it learned) and reads the last few when it starts. Transcripts stay where Claude and Codex keep them; the session id points to them.

`,ap` uses the first `projects` folder found walking up from Neovim's directory to `$HOME`, else `$HOME/projects` (created and `git init`-ed when missing). `repo:` is written with `~` and omitted when the `projects` folder is inside that repo.

## Tasks

```
- [ ] IN_PROGRESS pr: #8623 Add retry to webhook sender
  mode: factory · worktree: ../core-webhook-retry · target: %12 · agent: claude · session: 3f2a9c1e
  Result: Retries three times with backoff.
```

### Statuses

The word after the checkbox is the task's status. It is how you and the agent hand work back and forth, so check it first.

| Status | Means | Set by | Your move |
| --- | --- | --- | --- |
| *(none)* | Not started | you, when you write the task | `,aa` to pair on it, or `,af` on the change |
| `START` | Flagged to begin | `,af` (or you, by hand) | wait for the agent to pick it up |
| `IN_PROGRESS` | The agent is working | the agent | watch, or keep editing; edits merge |
| `PENDING` | **Waiting on you** | the agent, with a `claude-12 >>>` question | answer with `,an` and `,ar`; `,as` lists these first |
| `DONE` | Finished, box ticked `[x]` | the agent, with a `Result:` line | review with `,at`; the task folds closed |

```mermaid
stateDiagram-v2
    direction LR
    [*] --> START: ",af"
    [*] --> IN_PROGRESS: ",aa"
    START --> IN_PROGRESS: agent picks it up
    IN_PROGRESS --> PENDING: agent asks
    PENDING --> IN_PROGRESS: you answer
    IN_PROGRESS --> DONE: agent finishes
```

### Meta and result lines

- The meta line holds `key: value` pairs joined by ` · `: `mode` (`pair` or `factory`), `session` (agent session id), `worktree` (relative to the `tasks.md` folder, or absolute), `branch`, `target` (tmux pane or Rex block) and `agent`. `session` follows `agent`. The PR goes on the task line instead, between the status and the title (`- [x] DONE pr: #8623 Add retry`), so it shows when the task is folded; the plugin moves a `pr` it finds on the meta line there. The plugin writes `mode`, `target` and `agent`; the agent adds `worktree`, `branch` and `pr`, and the hook records `session`. Unknown keys are kept.
- The agent writes the `Result:` line.

### Folding

Each task with lines under it (meta, `Result:`, notes) is a fold; the task line stays visible, and the fold runs past empty lines while the text stays indented under the task. A tour inside a task is a fold nested in the task's fold; an older top-level `## Tour:` section is a fold of its own. DONE tasks and their tours open folded, and opening a DONE task leaves its tour closed. Use the usual keys: `za` toggles a task or tour, `zM` folds all, `zR` opens all.

## Notes

`>> text` is your note. An agent asks like a loud shell prompt, `<id> >>> text`, where the id is the agent and its pane (`claude-12` for tmux pane `%12`, or the last 6 characters of a Rex block). Each sits on its own line; in code, inside a comment:

```ruby
# claude-12 >>> Keep three retries?
# >> yes, the API flakes
```

`,ar` on an agent question, or on your `>>` reply right under one, sends it to the agent that asked; if that agent is gone it goes to the pair agent with a warning. Other notes go to the pair agent. Search `>>>` to jump between agent questions. The older `<id> > text` and `<< text` still count as agent questions.

Notes stand out in every buffer. An agent question gets an amber line, a `?` sign and a bold `claude-12 >>>` badge; your `>>` reply gets a teal line, a `>` sign and a teal badge. Override the colors with the `AgentWorkflowQuestion`, `AgentWorkflowPrompt`, `AgentWorkflowSign` and the matching `AgentWorkflowReply*` highlight groups.

A note applies where it sits. A note that ends with `?` is a question: the agent answers on the line under it as `claude-12 >>> answer` and changes nothing else, and you delete the pair when done or ask a follow-up with another `>>` line. Any other note is an instruction: the agent makes the change (and records it in `decisions.md` or `corrections.md` when it applies), then deletes the note. `,ar` and `,aR` save the buffer before sending.

## Tours

A tour walks through the task's PR. It sits inside the task, under the `Result:` line, with a heading that names the PR, then a list of relative links, each with a short note on the line under it:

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

`,at` loads the tour inside the task under the cursor. Older files with a top-level `## Tour: <task title>` section still work: `,at` falls back to the last one whose title matches the task.

In project markdown, `gf` on a link such as `[client.rb:25-45](../repo/client.rb#L25-L45)` opens the file at line 25, resolving the path from the markdown file's folder; `<C-o>` comes back. Off a link, `gf` works as usual.

## Notifications

- Open `changes/*/tasks.md` files are watched: on change the buffer reloads, a message shows when a task turns `PENDING` or `DONE`, and the statusline counts refresh.
- In Rex, a `rex events` stream warns when a task's agent block is blocked or errors.
- Agent hooks call `bin/agent-workflow-hook`, which forwards the event to Neovim through `$AGENT_WORKFLOW_NVIM` (set on agents the plugin starts) or `$NVIM`. Notifications show `<task title>: <message>`; `SessionStart` (or a Codex notification) records the session id on the open factory task whose `target` is the hook's pane or block. With no Neovim to reach, the script exits 0 and does nothing.

### Hook setup

The plugin does not edit agent settings. Add these yourself, with the path to your checkout.

Claude Code, `~/.claude/settings.json`:

```json
{
  "hooks": {
    "Notification": [
      { "hooks": [{ "type": "command", "command": "~/.vim/agent-workflow.nvim/bin/agent-workflow-hook claude" }] }
    ],
    "SessionStart": [
      { "hooks": [{ "type": "command", "command": "~/.vim/agent-workflow.nvim/bin/agent-workflow-hook claude" }] }
    ]
  }
}
```

Codex, `~/.codex/config.toml` (Codex passes the JSON payload as the last argument):

```toml
notify = ["/Users/<you>/.vim/agent-workflow.nvim/bin/agent-workflow-hook", "codex"]
```

`notify` takes a single command. If you already have one, call the hook from it with the same last argument.

## Agent edits while you type

Every file you have open merges outside changes instead of prompting. A file watcher picks up the agent's writes as they land, without waiting for focus or `:checktime`. When the agent writes a file you have open:

- No unsaved edits: the buffer reloads.
- Unsaved edits: your edits are merged onto the agent's version with `git merge-file`, against the text you last loaded or saved. The buffer stays unsaved, so nothing reaches disk until `:w`.
- Both changed the same lines: the buffer gets `<<<<<<< mine` / `>>>>>>> agent` markers and an error diagnostic on each (`]d` jumps); keep one side and delete the markers.

Project files (inside a folder with `_index.md`) also save when you leave insert mode, unless they hold conflict markers, so the agent sees finished edits. Every save the plugin makes, including the one before `,ar` or `,aa`, first merges what the agent wrote since your last load or save, so it never writes over the agent's work; on a conflict it leaves the markers and does not save.

Files outside projects are never saved for you on leaving insert mode. Without `git`, files keep Neovim's usual prompt.

## Vale (optional)

With [Vale](https://vale.sh) installed (`brew install vale`), markdown files inside a project (a folder with `_index.md`) are linted on open and save, and the alerts show as Neovim diagnostics (`]d`, `[d`, `<C-w>d`). `,al` (`:AgentWorkflow lint`) lints the current file on demand. The config is `vale/.vale.ini`: the Google style with its noisiest rules off, plus the plugin's own `AgentWorkflow` rules (filler words, chat talk, hedging, sentence length). The Google package is downloaded with `vale sync` on the first lint. Without Vale, nothing runs and nothing else changes.

## Agent skill

`skill/agent-workflow/` is a skill that teaches agents the workflow: the project layout, task lines, behavior files, notes, tours, pair and factory mode, and how to turn a loose folder (a todo file, a tech brief) into a project. Its `references/` are the single source for the rules; the prompts the plugin sends point at them instead of repeating them, and `,ap` builds `proposal.md` from `templates/proposal.md`.

Link it where your agents look for skills:

```sh
ln -s ~/.vim/agent-workflow.nvim/skill/agent-workflow ~/.agents/skills/agent-workflow
```

## Tests

```sh
tests/run.sh                        # every spec
tests/run.sh tests/tasks_spec.lua   # one spec
```

Headless Neovim with sandboxed XDG dirs and `TMUX`, `NVIM` and `REX_*` unset. Adapters run on a fake command runner; the tmux integration spec uses a private server (`tmux -L agent-workflow-test`) and kills it afterwards.
