local t = require('harness')
local feedback = require('agent_workflow.feedback')
local agent = require('agent_workflow.agent')

local function fake_adapter()
  local adapter = { name = 'tmux' }
  function adapter.split() return { terminal = 'tmux', id = '%7', kind = 'claude', command = 'claude' } end
  function adapter.send() end
  return adapter
end

t.describe('feedback', function()
  t.it('shows a dispatch note and clears it after the delay', function()
    feedback.ok('sent', 30)
    t.eq(feedback.current(), 'sent')
    vim.wait(200, function() return feedback.current() == nil end)
    t.eq(feedback.current(), nil)
  end)

  t.it('keeps a newer note when an older one times out', function()
    feedback.ok('first', 20)
    feedback.ok('second', 500)
    vim.wait(100)
    t.eq(feedback.current(), 'second')
  end)

  t.it('confirms when an agent starts and when a prompt is sent', function()
    local started = agent.spawn(fake_adapter(), { kind = 'claude', prompt = 'Go' })
    t.eq(feedback.current(), 'agent_workflow: started claude-7')
    agent.send(fake_adapter(), started, 'more')
    t.eq(feedback.current(), 'agent_workflow: sent to claude-7')
  end)
end)
