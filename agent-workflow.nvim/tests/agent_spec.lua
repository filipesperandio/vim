local t = require('harness')
local agent = require('agent_workflow.agent')

local function claude(id) return { terminal = 'tmux', id = id, kind = 'claude', command = 'claude' } end
local function codex(id) return { terminal = 'tmux', id = id, kind = 'codex', command = 'codex' } end

local function fake_adapter(agents)
  local adapter = { name = 'tmux', splits = {}, sent = {} }
  function adapter.list_agents() return agents end
  function adapter.split(cwd, cmd, opts)
    table.insert(adapter.splits, { cwd = cwd, cmd = cmd, opts = opts })
    return { terminal = 'tmux', id = '%new', kind = agent.kind_of(cmd[1]), command = cmd[1] }
  end
  function adapter.send(target, text, opts) table.insert(adapter.sent, { target, text, opts }) end
  return adapter
end

local function write_tasks(lines)
  local dir = t.tmpdir()
  local path = dir .. '/tasks.md'
  vim.fn.writefile(lines, path)
  return path
end

t.describe('agent', function()
  t.it('shortens a target to the id an agent writes in its questions', function()
    t.eq(agent.short_id('%12'), '12')
    t.eq(agent.short_id('block:01a20e18-52b5-7dfa-a57d-f3208a4620f4'), '4620f4')
  end)

  t.before_each(function()
    agent.unpin(0)
    agent.forget_factories()
  end)

  t.it('recognizes Claude, its version title and Codex', function()
    t.eq(agent.kind_of('claude'), 'claude')
    t.eq(agent.kind_of('2.1.331'), 'claude')
    t.eq(agent.kind_of('/usr/local/bin/claude'), 'claude')
    t.eq(agent.kind_of('codex'), 'codex')
    t.eq(agent.kind_of('zsh'), nil)
    t.eq(agent.kind_of(nil), nil)
  end)

  t.it('picks the last Claude, falling back to the last Codex', function()
    t.eq(agent.pick({ claude('%1'), codex('%2'), claude('%3'), codex('%4') }).id, '%3')
    t.eq(agent.pick({ codex('%2'), codex('%4') }).id, '%4')
    t.eq(agent.pick({}), nil)
  end)

  t.it('skips excluded targets when picking', function()
    local agents = { claude('%1'), claude('%3'), codex('%4') }
    t.eq(agent.pick(agents, { exclude = { ['%3'] = true } }).id, '%1')
    t.eq(agent.pick(agents, { exclude = { ['%1'] = true, ['%3'] = true } }).id, '%4')
  end)

  t.it('collects targets of factory tasks', function()
    t.eq(agent.factory_targets({
      { meta = { mode = 'factory', target = '%3' } },
      { meta = { mode = 'pair', target = '%1' } },
      { meta = { mode = 'factory' } },
      { meta = {} },
    }), { ['%3'] = true })
  end)

  t.it('pins per tab', function()
    agent.pin('%5', 0)
    t.eq(agent.pinned(0), '%5')
    vim.cmd('tabnew')
    t.eq(agent.pinned(0), nil)
    vim.cmd('tabclose')
    t.eq(agent.pinned(), '%5')
    agent.unpin()
    t.eq(agent.pinned(0), nil)
  end)

  t.it('builds start and resume commands', function()
    t.eq(agent.command('claude'), { 'claude' })
    t.eq(agent.command('claude', { resume = 'abc' }), { 'claude', '--resume', 'abc' })
    t.eq(agent.command('codex'), { 'codex' })
    t.eq(agent.command('codex', { resume = 'abc' }), { 'codex', 'resume', 'abc' })
    t.eq(agent.command('claude', { prompt = 'Do it' }), { 'claude', 'Do it' })
  end)

  t.it('hands the first prompt to a spawned pair agent and says it spawned', function()
    local adapter = fake_adapter({})
    local paired, spawned = agent.for_pair({ adapter = adapter, tabpage = 0, project = { dir = '/p/x', index = {} } }, { prompt = 'Pair' })
    t.eq(paired.id, '%new')
    t.eq(spawned, true)
    t.eq(adapter.splits[1].cmd, { 'claude', 'Pair' })
    local again, spawned_again = agent.for_pair({ adapter = fake_adapter({ claude('%1') }), tabpage = 1 }, { prompt = 'Pair' })
    t.eq({ again.id, spawned_again }, { '%1', false })
  end)

  t.it('hands the first prompt to a factory agent', function()
    local adapter = fake_adapter({})
    agent.for_factory({ adapter = adapter }, { kind = 'claude', cwd = '/wt', prompt = 'Go' })
    t.eq(adapter.splits[1].cmd, { 'claude', 'Go' })
  end)

  t.it('spawns with the Neovim server address in the env', function()
    local adapter = fake_adapter({})
    local spawned = agent.spawn(adapter, { cwd = '/repo', kind = 'codex', resume = 's1' })
    t.eq(spawned.kind, 'codex')
    t.eq(adapter.splits[1], {
      cwd = '/repo', cmd = { 'codex', 'resume', 's1' }, opts = { env = { AGENT_WORKFLOW_NVIM = vim.v.servername } },
    })
  end)

  t.it('pairs with the pinned agent while it is listed', function()
    local adapter = fake_adapter({ claude('%1'), claude('%2') })
    agent.pin('%1', 0)
    t.eq(agent.for_pair({ adapter = adapter, tabpage = 0 }).id, '%1')
    agent.pin('%gone', 0)
    t.eq(agent.for_pair({ adapter = adapter, tabpage = 0 }).id, '%2')
  end)

  t.it('pairs with the last agent that is not a factory session', function()
    local tasks_path = write_tasks({
      '- [ ] IN_PROGRESS Build it',
      '  mode: factory · target: %2 · agent: claude',
    })
    local adapter = fake_adapter({ claude('%1'), claude('%2') })
    t.eq(agent.for_pair({ adapter = adapter, tabpage = 0, tasks_path = tasks_path }).id, '%1')
    t.eq(#adapter.splits, 0)
  end)

  t.it('skips factory sessions recorded in any change of the project', function()
    local dir = t.tmpdir()
    vim.fn.mkdir(dir .. '/changes/one', 'p')
    vim.fn.writefile({ '- [ ] START A', '  mode: factory · target: %2' }, dir .. '/changes/one/tasks.md')
    local project = { root = vim.fs.dirname(dir), dir = dir, name = vim.fs.basename(dir), index = { branches = {} } }
    local adapter = fake_adapter({ claude('%1'), claude('%2') })
    t.eq(agent.for_pair({ adapter = adapter, tabpage = 0, project = project }).id, '%1')
  end)

  t.it('skips factory agents it spawned even when no file records them', function()
    local spawner = fake_adapter({})
    agent.for_factory({ adapter = spawner }, { cwd = '/wt' })
    local adapter = fake_adapter({ claude('%1'), claude('%new') })
    t.eq(agent.for_pair({ adapter = adapter, tabpage = 0 }).id, '%1')
  end)

  t.it('spawns and pins Claude in the repo when no agent is free', function()
    local adapter = fake_adapter({ codex('%2') })
    local project = { dir = '/p/x', index = { repo = '/repo', branches = {} } }
    local tasks_path = write_tasks({ '- [ ] A', '  mode: factory · target: %2' })
    local paired = agent.for_pair({ adapter = adapter, tabpage = 0, project = project, tasks_path = tasks_path })
    t.eq(paired.id, '%new')
    t.eq(adapter.splits[1].cwd, '/repo')
    t.eq(adapter.splits[1].cmd, { 'claude' })
    t.eq(agent.pinned(0), '%new')
  end)

  t.it('falls back to the project dir when it has no repo', function()
    local adapter = fake_adapter({})
    agent.for_pair({ adapter = adapter, tabpage = 0, project = { dir = '/p/x', index = { branches = {} } } })
    t.eq(adapter.splits[1].cwd, '/p/x')
  end)

  t.it('always spawns a new agent for factory', function()
    local adapter = fake_adapter({ claude('%1') })
    local spawned = agent.for_factory({ adapter = adapter }, { kind = 'codex', cwd = '/wt' })
    t.eq(spawned.id, '%new')
    t.eq(adapter.splits[1].cwd, '/wt')
    t.eq(adapter.splits[1].cmd, { 'codex' })
    t.eq(agent.pinned(0), nil)
  end)

  t.it('requires a terminal', function()
    t.raises(function() agent.for_pair({ tabpage = 0 }) end, 'not inside tmux or Rex')
    t.raises(function() agent.for_factory({}, {}) end, 'not inside tmux or Rex')
  end)

  t.it('sends and submits', function()
    local adapter = fake_adapter({})
    agent.send(adapter, claude('%1'), 'hello')
    t.eq(adapter.sent, { { '%1', 'hello', { submit = true } } })
  end)
end)
