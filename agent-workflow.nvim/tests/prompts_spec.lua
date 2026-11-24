local t = require('harness')
local prompts = require('agent_workflow.prompts')

local tasks_path = '/p/changes/retry/tasks.md'
local task = { index = 3, title = 'Add retry to webhook sender' }

local function has(text, fragment)
  t.truthy(text:find(fragment, 1, true), string.format('%q in %q', fragment, text))
end

local function lacks(text, fragment)
  t.falsy(text:find(fragment, 1, true), string.format('%q in %q', fragment, text))
end

t.describe('prompts.pair', function()
  t.it('points at the task by number in the tasks file and asks for one step at a time', function()
    local text = prompts.pair({ tasks_path = tasks_path, task = task })
    has(text, 'task 3 ("Add retry to webhook sender") of /p/changes/retry/tasks.md')
    has(text, 'one step at a time')
    has(text, 'what, why and which files')
    has(text, '## Tour: Add retry to webhook sender')
    has(text, 'PENDING')
    has(text, 'wait for my notes')
  end)

  t.it('stays a single short line', function()
    local text = prompts.pair({ tasks_path = tasks_path, task = task })
    lacks(text, '\n')
    t.truthy(#text < 500, 'length ' .. #text)
  end)
end)

t.describe('prompts.factory', function()
  local function factory(overrides)
    return prompts.factory(vim.tbl_extend('force', { tasks_path = tasks_path, task = task, kind = 'claude', ultra_code = false }, overrides or {}))
  end

  t.it('sends the agent off on its own in a worktree', function()
    local text = factory()
    has(text, 'task 3 ("Add retry to webhook sender") of /p/changes/retry/tasks.md')
    has(text, 'on your own')
    has(text, 'git worktree')
    has(text, 'session: <your session id> · worktree: <its path>')
    has(text, 'keeping the keys already there')
  end)

  t.it('asks for status, result, tour and decisions', function()
    local text = factory()
    has(text, 'IN_PROGRESS')
    has(text, 'DONE (and tick its checkbox) or PENDING')
    has(text, '"Result:" line')
    has(text, '## Tour: Add retry to webhook sender')
    has(text, '/p/changes/retry/decisions.md')
  end)

  t.it('leaves out ultracode by default', function()
    lacks(factory(), 'ultracode')
  end)

  t.it('asks for ultracode when requested', function()
    has(factory({ ultra_code = true }), 'ultracode')
    lacks(factory({ ultra_code = true }), 'ultra_code')
  end)

  t.it('does not send the Claude keyword to Codex', function()
    lacks(factory({ ultra_code = true, kind = 'codex' }), 'ultracode')
  end)
end)

t.describe('prompts.resolve', function()
  t.it('names the note by path and line', function()
    local text = prompts.resolve_note({ path = '/r/app/sender.rb', lnum = 40, text = 'Why three retries?' })
    has(text, '/r/app/sender.rb:40')
    has(text, 'delete the note')
    has(text, 'decisions.md or corrections.md')
  end)

  t.it('asks for every note in a file', function()
    local text = prompts.resolve_file('/r/app/sender.rb')
    has(text, 'every >> note in /r/app/sender.rb')
    has(text, 'delete the note')
  end)
end)
