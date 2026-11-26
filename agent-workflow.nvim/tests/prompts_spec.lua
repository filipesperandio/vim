local t = require('harness')
local prompts = require('agent_workflow.prompts')
local skill = require('agent_workflow.skill')

local function has(text, fragment)
  t.truthy(text:find(fragment, 1, true), string.format('%q in %q', fragment, text))
end

local function lacks(text, fragment)
  t.falsy(text:find(fragment, 1, true), string.format('%q in %q', fragment, text))
end

t.describe('prompts', function()
  t.it('loads the skill first, with the right sigil per agent', function()
    t.truthy(vim.startswith(prompts.resolve_file('/f.md', 'claude'), '/agent-workflow '))
    t.truthy(vim.startswith(prompts.resolve_file('/f.md', 'codex'), '$agent-workflow '))
    t.truthy(vim.startswith(prompts.resolve_file('/f.md'), '/agent-workflow '))
  end)

  t.it('points pair mode at the task and the pair rules', function()
    local text = prompts.pair({ tasks_path = '/p/changes/retry/tasks.md', task = { index = 3, title = 'Add retry' } })
    has(text, 'task 3 ("Add retry") of /p/changes/retry/tasks.md')
    has(text, skill.reference('pair'))
    lacks(text, '\n')
  end)

  t.it('asks about a line range, with or without a request', function()
    has(prompts.ask({ path = '/p/_index.md', from = 3, to = 5, request = 'tighten this' }), '/p/_index.md:L3-L5. tighten this')
    has(prompts.ask({ path = '/p/_index.md', from = 3, to = 5, request = '  ' }), 'Act on what it says')
  end)

  t.it('sends the whole change to the factory', function()
    local text = prompts.factory_change({ change_dir = '/p/changes/retry' })
    has(text, 'change in /p/changes/retry')
    has(text, 'every task')
    has(text, skill.reference('factory'))
    has(text, '/p/changes/retry/decisions.md')
    lacks(text, 'ultracode')
  end)

  t.it('sends a free request to the factory', function()
    local text = prompts.factory_request({ request = ' make it a project ', path = '/p/_index.md', lnum = 2 })
    has(text, 'make it a project (started from /p/_index.md:2)')
    has(text, skill.reference('factory'))
  end)

  t.it('asks for ultracode only from Claude', function()
    has(prompts.factory_change({ change_dir = '/c', ultra_code = true, kind = 'claude' }), 'Use ultracode.')
    lacks(prompts.factory_change({ change_dir = '/c', ultra_code = true, kind = 'codex' }), 'ultracode')
  end)

  t.it('names notes by path and line', function()
    local text = prompts.resolve_note({ path = '/r/app.rb', lnum = 40 })
    has(text, '/r/app.rb:40')
    has(text, skill.reference('notes'))
    has(prompts.resolve_file('/r/app.rb'), 'every >> note in /r/app.rb')
  end)
end)
