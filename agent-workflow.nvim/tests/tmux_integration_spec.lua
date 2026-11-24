local t = require('harness')
local runner = require('agent_workflow.runner').default
local tmux = require('agent_workflow.terminal.tmux')

local SOCKET = 'agent-workflow-test'

local function server(args)
  return runner.run(vim.list_extend({ 'tmux', '-L', SOCKET }, args))
end

if vim.fn.executable('tmux') == 0 then
  print('skip tmux integration: tmux not installed')
  return
end

t.describe('tmux adapter on a private server', function()
  local dir = t.tmpdir()
  server({ 'kill-server' })
  local started = server({ 'new-session', '-d', '-s', 'test', '-x', '200', '-y', '50', 'sh' })

  t.it('starts the private server', function()
    t.eq(started.code, 0, started.stderr)
  end)

  local adapter = tmux.new(runner, { socket = SOCKET })

  t.it('splits in cwd with env, sends text and focuses', function()
    local pane = adapter.split(dir, { 'sh' }, { env = { AGENT_WORKFLOW_NVIM = 'addr' } })
    t.truthy(pane.id:match('^%%%d+$'), pane.id)
    t.eq(pane.kind, nil)

    adapter.send(pane.id, 'echo "$AGENT_WORKFLOW_NVIM $(pwd)" > out.txt')
    local out = dir .. '/out.txt'
    vim.wait(3000, function() return vim.fn.filereadable(out) == 1 and #vim.fn.readfile(out) > 0 end, 50)
    local line = vim.fn.readfile(out)[1] or ''
    t.eq(vim.uv.fs_realpath(line:match('^addr (.*)$') or ''), vim.uv.fs_realpath(dir))

    adapter.focus(pane.id)
    local active = server({ 'display-message', '-p', '#{pane_id}' })
    t.eq(vim.trim(active.stdout), pane.id)
  end)

  t.it('lists no agents among plain shells', function()
    t.eq(adapter.list_agents(), {})
  end)

  t.it('raises on an unknown pane', function()
    t.raises(function() adapter.focus('%999') end, '^tmux: ')
  end)

  server({ 'kill-server' })
end)
