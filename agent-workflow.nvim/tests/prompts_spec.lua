local t = require('harness')
local prompts = require('agent_workflow.prompts')
local skill = require('agent_workflow.skill')

local tasks_path = '/p/changes/retry/tasks.md'
local task = { index = 3, title = 'Add retry to webhook sender' }

local function has(text, fragment)
  t.truthy(text:find(fragment, 1, true), string.format('%q in %q', fragment, text))
end

local function lacks(text, fragment)
  t.falsy(text:find(fragment, 1, true), string.format('%q in %q', fragment, text))
end

t.describe('prompts.pair', function()
  t.it('points at the task and the pair rules', function()
    local text = prompts.pair({ tasks_path = tasks_path, task = task })
    has(text, 'task 3 ("Add retry to webhook sender") of /p/changes/retry/tasks.md')
    has(text, skill.reference('pair'))
    has(text, skill.path('SKILL.md'))
  end)

  t.it('stays a single line', function()
    lacks(prompts.pair({ tasks_path = tasks_path, task = task }), '\n')
  end)
end)

t.describe('prompts.factory', function()
  local function factory(overrides)
    return prompts.factory(vim.tbl_extend('force', { tasks_path = tasks_path, task = task, kind = 'claude', ultra_code = false }, overrides or {}))
  end

  t.it('sends the agent off on its own with the factory rules', function()
    local text = factory()
    has(text, 'task 3 ("Add retry to webhook sender") of /p/changes/retry/tasks.md')
    has(text, 'on your own')
    has(text, skill.reference('factory'))
    has(text, skill.path('SKILL.md'))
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
  t.it('names the note by path and line and the note rules', function()
    local text = prompts.resolve_note({ path = '/r/app/sender.rb', lnum = 40, text = 'Why three retries?' })
    has(text, '/r/app/sender.rb:40')
    has(text, skill.reference('notes'))
  end)

  t.it('asks for every note in a file', function()
    local text = prompts.resolve_file('/r/app/sender.rb')
    has(text, 'every >> note in /r/app/sender.rb')
    has(text, skill.reference('notes'))
  end)
end)
