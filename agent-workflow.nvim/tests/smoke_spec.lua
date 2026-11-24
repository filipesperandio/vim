local t = require('harness')

local modules = {
  'agent_workflow.project',
  'agent_workflow.tasks',
  'agent_workflow.notes',
  'agent_workflow.tour',
  'agent_workflow.agent',
  'agent_workflow.prompts',
  'agent_workflow.notify',
  'agent_workflow.status',
  'agent_workflow.actions',
  'agent_workflow.runner',
  'agent_workflow.terminal',
  'agent_workflow.terminal.tmux',
  'agent_workflow.terminal.rex',
}

t.describe('agent_workflow', function()
  t.it('loads every module', function()
    for _, name in ipairs(modules) do
      t.truthy(require(name), name)
    end
  end)

  t.it('merges setup options over the defaults', function()
    local config = require('agent_workflow').setup({ agent = 'codex' })
    t.eq(config.agent, 'codex')
    t.eq(config.keymaps, true)
  end)

  t.it('runs commands through the default runner', function()
    local result = require('agent_workflow.runner').default.run({ 'printf', 'hi' })
    t.eq(result, { code = 0, stdout = 'hi', stderr = '' })
  end)

  t.it('returns no stream when the command cannot start', function()
    t.eq(require('agent_workflow.runner').default.stream({ 'agent-workflow-missing-binary' }, function() end), nil)
  end)

  t.it('sets up inside Rex without the rex binary', function()
    local saved_path = vim.env.PATH
    vim.env.REX_BLOCK, vim.env.PATH = 'block:x', ''
    local ok, err = pcall(require('agent_workflow').setup, { keymaps = false })
    vim.env.REX_BLOCK, vim.env.PATH = nil, saved_path
    t.truthy(ok, tostring(err))
  end)

  t.it('records calls on the fake runner', function()
    local fake = require('fake_runner').new({ { { 'tmux', 'list-panes' }, { stdout = '%1 1 claude\n' } } })
    t.eq(fake.run({ 'tmux', 'list-panes', '-F', 'x' }).stdout, '%1 1 claude\n')
    t.eq(fake.calls[1].cmd, { 'tmux', 'list-panes', '-F', 'x' })
  end)

  t.it('builds adapters on an injected runner', function()
    local fake = require('fake_runner').new({ { { 'tmux', 'list-panes' }, { stdout = '%1 0 zsh\n%2 1 claude\n' } } })
    local adapter = require('agent_workflow.terminal.tmux').new(fake)
    t.eq(adapter.name, 'tmux')
    t.eq(vim.tbl_map(function(a) return a.id end, adapter.list_agents()), { '%2' })
  end)

  t.it('detects the innermost terminal', function()
    local detect = require('agent_workflow.terminal').detect
    local fake = require('fake_runner').new()
    t.eq(detect({ TMUX = '/tmp/s', REX_BLOCK = 'b1' }, fake).name, 'tmux')
    t.eq(detect({ REX_BLOCK = 'b1' }, fake).name, 'rex')
    t.eq(detect({}, fake), nil)
  end)
end)
