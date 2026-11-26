local t = require('harness')
local fake_runner = require('fake_runner')
local tmux = require('agent_workflow.terminal.tmux')

local function cmds(fake)
  return vim.tbl_map(function(call) return call.cmd end, fake.calls)
end

t.describe('tmux adapter', function()
  t.it('lists Claude and Codex panes in layout order', function()
    local fake = fake_runner.new({
      { { 'tmux', 'list-panes' }, { stdout = '%1 0 nvim\n%2 1 claude\n%3 2 zsh\n%4 3 2.1.331\n%5 4 codex\n' } },
    })
    t.eq(tmux.new(fake).list_agents(), {
      { terminal = 'tmux', id = '%2', kind = 'claude', command = 'claude' },
      { terminal = 'tmux', id = '%4', kind = 'claude', command = '2.1.331' },
      { terminal = 'tmux', id = '%5', kind = 'codex', command = 'codex' },
    })
    t.eq(fake.calls[1].cmd, { 'tmux', 'list-panes', '-F', '#{pane_id} #{pane_index} #{pane_current_command}' })
  end)

  t.it('splits with cwd, env and command and returns the new pane', function()
    local fake = fake_runner.new({ { { 'tmux', 'split-window' }, { stdout = '%9\n' } } })
    local agent = tmux.new(fake).split('/repo', { 'claude', '--resume', 'abc' }, { env = { B = '2', A = '1' } })
    t.eq(agent, { terminal = 'tmux', id = '%9', kind = 'claude', command = 'claude' })
    t.eq(fake.calls[1].cmd, {
      'tmux', 'split-window', '-h', '-P', '-F', '#{pane_id}', '-c', '/repo',
      '-e', 'A=1', '-e', 'B=2', '--', 'claude', '--resume', 'abc',
    })
  end)

  t.it('sends a single line literally, then Enter', function()
    local fake = fake_runner.new()
    tmux.new(fake).send('%2', '-work on task 1', {})
    t.eq(cmds(fake), {
      { 'tmux', 'send-keys', '-t', '%2', '-l', '--', '-work on task 1' },
      { 'tmux', 'send-keys', '-t', '%2', 'Enter' },
    })
  end)

  t.it('pastes multi-line text with bracketed paste', function()
    local fake = fake_runner.new()
    tmux.new(fake).send('%2', 'one\ntwo')
    t.eq(cmds(fake), {
      { 'tmux', 'load-buffer', '-b', 'agent-workflow', '-' },
      { 'tmux', 'paste-buffer', '-p', '-d', '-b', 'agent-workflow', '-t', '%2' },
      { 'tmux', 'send-keys', '-t', '%2', 'Enter' },
    })
    t.eq(fake.calls[1].opts.stdin, 'one\ntwo')
  end)

  t.it('skips Enter when submit is false', function()
    local fake = fake_runner.new()
    tmux.new(fake).send('%2', 'hi', { submit = false })
    t.eq(#fake.calls, 1)
  end)

  t.it('focuses a pane', function()
    local fake = fake_runner.new()
    tmux.new(fake).focus('%3')
    t.eq(fake.calls[1].cmd, { 'tmux', 'select-pane', '-t', '%3' })
  end)

  t.it('prefixes every call with the socket', function()
    local fake = fake_runner.new()
    tmux.new(fake, { socket = 'agent-workflow-test' }).focus('%3')
    t.eq(fake.calls[1].cmd, { 'tmux', '-L', 'agent-workflow-test', 'select-pane', '-t', '%3' })
  end)

  t.it('raises tmux errors with stderr', function()
    local fake = fake_runner.new({ { { 'tmux', 'select-pane' }, { code = 1, stderr = "can't find pane: %7\n" } } })
    t.raises(function() tmux.new(fake).focus('%7') end, "^tmux: can't find pane: %%7$")
  end)

  t.it('reports no status or events support', function()
    local adapter = tmux.new(fake_runner.new())
    t.eq(adapter.supports, { status = false, events = false })
    t.eq(adapter.status('%1'), nil)
    t.eq(adapter.events(function() end), nil)
  end)
end)
