local t = require('harness')
local actions = require('agent_workflow.actions')
local agent = require('agent_workflow.agent')
local notify = require('agent_workflow.notify')
local tasks = require('agent_workflow.tasks')
local terminal = require('agent_workflow.terminal')
local workflow = require('agent_workflow')

local messages, adapter

vim.notify = function(message, level)
  table.insert(messages, { message = message, level = level })
end

local function fake_adapter(agents)
  local fake = { name = 'tmux', agents = agents, splits = {}, sent = {}, focused = {} }
  function fake.list_agents() return fake.agents end
  function fake.split(cwd, cmd, opts)
    table.insert(fake.splits, { cwd = cwd, cmd = cmd, opts = opts })
    return { terminal = 'tmux', id = '%new', kind = agent.kind_of(cmd[1]), command = cmd[1] }
  end
  function fake.send(target, text) table.insert(fake.sent, { target = target, text = text }) end
  function fake.focus(target) table.insert(fake.focused, target) end
  return fake
end

local function claude(id) return { terminal = 'tmux', id = id, kind = 'claude', command = 'claude' } end

local function real_tmpdir()
  return vim.fs.normalize(vim.uv.fs_realpath(t.tmpdir()))
end

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
end

local function project_with_tasks(lines)
  local dir = real_tmpdir() .. '/demo'
  write(dir .. '/_index.md', { '---', 'repo: ' .. dir .. '/repo', 'branches:', '  - main', '---', '# demo' })
  vim.fn.mkdir(dir .. '/repo', 'p')
  local path = dir .. '/changes/demo/tasks.md'
  write(path, lines)
  return dir, path
end

local function edit(path, lnum)
  vim.cmd('silent! %bwipeout!')
  vim.cmd.edit(vim.fn.fnameescape(path))
  vim.api.nvim_win_set_cursor(0, { lnum, 0 })
end

local function task_on(path, line)
  return tasks.at(tasks.parse(vim.fn.readfile(path)), line)
end

local function errors()
  return vim.tbl_map(function(m) return m.message end, vim.tbl_filter(function(m)
    return m.level == vim.log.levels.ERROR
  end, messages))
end

local TASKS = {
  '# Tasks',
  '',
  '- [ ] START Write the parser',
  '- [ ] Add the writer',
  '',
  '## Tour: Add the writer',
  '',
  '1. [tasks.lua:3](../../repo/tasks.lua#L3) Writer entry point',
}

t.describe('actions', function()
  t.before_each(function()
    messages = {}
    adapter = fake_adapter({ claude('%1') })
    terminal.detect = function() return adapter end
    notify.stop_all()
    agent.unpin(0)
    agent.forget_factories()
    workflow.setup({ keymaps = false, notify = false })
  end)

  t.it('pairs with the running agent and records it on the task', function()
    local _, path = project_with_tasks(TASKS)
    edit(path, 4)
    actions.pair()
    t.eq(#adapter.splits, 0)
    t.eq(adapter.sent[1].target, '%1')
    t.truthy(adapter.sent[1].text:find('task 2 ("Add the writer") of ' .. path, 1, true))
    t.eq(task_on(path, 4).meta, { mode = 'pair', target = '%1', agent = 'claude' })
  end)

  t.it('starts Claude in the repo with the pair prompt when no agent runs', function()
    local dir, path = project_with_tasks(TASKS)
    adapter.agents = {}
    edit(path, 3)
    actions.pair()
    t.eq(#adapter.sent, 0)
    t.eq(adapter.splits[1].cwd, dir .. '/repo')
    t.eq(adapter.splits[1].cmd[1], 'claude')
    t.truthy(adapter.splits[1].cmd[2]:find('Pair with me on task 1', 1, true))
    t.eq(agent.pinned(0), '%new')
  end)

  t.it('sends a factory task to a new agent and marks it START', function()
    local dir, path = project_with_tasks(TASKS)
    workflow.setup({ keymaps = false, notify = false, agent = 'codex' })
    edit(path, 4)
    actions.factory()
    t.eq(adapter.splits[1].cwd, dir .. '/repo')
    t.eq(adapter.splits[1].cmd[1], 'codex')
    t.truthy(adapter.splits[1].cmd[2]:find('on your own', 1, true))
    local task = task_on(path, 4)
    t.eq(task.status, 'START')
    t.eq(task.meta, { mode = 'factory', target = '%new', agent = 'codex' })
    t.eq(vim.fn.readfile(path)[5], '  mode: factory · target: %new · agent: codex')
  end)

  t.it('keeps factory meta when pairing on a factory task', function()
    local _, path = project_with_tasks(TASKS)
    edit(path, 4)
    actions.factory()
    adapter.agents = { claude('%1'), claude('%new') }
    edit(path, 4)
    actions.pair()
    t.eq(adapter.sent[1].target, '%1')
    t.eq(task_on(path, 4).meta, { mode = 'factory', target = '%new', agent = 'claude' })
    agent.forget_factories()
    edit(path, 3)
    actions.pair()
    t.eq(adapter.sent[2].target, '%1')
  end)

  t.it('saves unsaved edits before pairing on a new task', function()
    local _, path = project_with_tasks(TASKS)
    edit(path, 1)
    vim.api.nvim_buf_set_lines(0, 1, 1, false, { '- [ ] Typed just now' })
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    actions.pair()
    t.eq(task_on(path, 2).meta, { mode = 'pair', target = '%1', agent = 'claude' })
    t.falsy(vim.bo.modified)
  end)

  t.it('asks for the agent and ultracode in factory_ask', function()
    local _, path = project_with_tasks(TASKS)
    local answers = { 'claude', 'yes' }
    local real_select = vim.ui.select
    vim.ui.select = function(_, _, on_choice) on_choice(table.remove(answers, 1)) end
    edit(path, 3)
    actions.factory_ask()
    vim.ui.select = real_select
    t.eq(adapter.splits[1].cmd[1], 'claude')
    t.truthy(adapter.splits[1].cmd[2]:find('Use ultracode.', 1, true))
  end)

  t.it('resolves the note under the cursor through the pair agent', function()
    local dir = real_tmpdir()
    local file = dir .. '/app.rb'
    write(file, { 'def a', '  # >> Why three retries?', 'end' })
    edit(file, 2)
    actions.resolve()
    t.truthy(adapter.sent[1].text:find(file .. ':2', 1, true))
  end)

  t.it('resolves every note in the file', function()
    local file = real_tmpdir() .. '/notes.md'
    write(file, { '>> one' })
    edit(file, 1)
    actions.resolve_file()
    t.truthy(adapter.sent[1].text:find('every >> note in ' .. file, 1, true))
  end)

  t.it('focuses a running factory agent', function()
    local _, path = project_with_tasks({ '- [ ] IN_PROGRESS Build', '  mode: factory · target: %1 · session: s1' })
    edit(path, 1)
    actions.open()
    t.eq(adapter.focused, { '%1' })
  end)

  t.it('resumes a gone session in the worktree and records the new target', function()
    local dir, path = project_with_tasks({
      '- [ ] PENDING Build',
      '  mode: factory · target: %9 · session: s1 · worktree: ../../repo · agent: codex',
    })
    edit(path, 1)
    actions.open()
    t.eq(adapter.splits[1].cwd, dir .. '/repo')
    t.eq(adapter.splits[1].cmd, { 'codex', 'resume', 's1' })
    t.eq(task_on(path, 1).meta.target, '%new')
  end)

  t.it('resumes in the repo when the worktree is gone', function()
    local dir, path = project_with_tasks({
      '- [x] DONE Build',
      '  mode: factory · target: %9 · session: s1 · worktree: ../../gone',
    })
    edit(path, 1)
    actions.open()
    t.eq(adapter.splits[1].cwd, dir .. '/repo')
  end)

  t.it('refuses a session id that looks like a flag', function()
    local _, path = project_with_tasks({
      '- [ ] PENDING Build',
      '  mode: factory · target: %9 · session: --dangerously-skip-permissions',
    })
    edit(path, 1)
    t.raises(function() actions.open() end, 'invalid session id')
    t.eq(#adapter.splits, 0)
  end)

  t.it('changes the tab directory into the worktree', function()
    local dir, path = project_with_tasks({ '- [ ] PENDING Build', '  worktree: ../../repo' })
    edit(path, 2)
    actions.worktree()
    t.eq(vim.uv.fs_realpath(vim.fn.getcwd()), dir .. '/repo')
    vim.cmd.tcd(vim.fn.fnameescape(dir))
  end)

  t.it('lists open tasks in quickfix, PENDING first', function()
    local _, path = project_with_tasks({ '- [ ] START A', '- [x] DONE B', '- [ ] PENDING C' })
    edit(path, 1)
    actions.status()
    local texts = vim.tbl_map(function(item) return item.text end, vim.fn.getqflist())
    t.eq(texts, { 'PENDING C', 'START A' })
    vim.cmd.cclose()
  end)

  t.it('loads the task tour into quickfix', function()
    local dir, path = project_with_tasks(TASKS)
    edit(path, 4)
    actions.tour()
    local item = vim.fn.getqflist()[1]
    t.eq(vim.uv.fs_realpath(vim.api.nvim_buf_get_name(item.bufnr)) or vim.api.nvim_buf_get_name(item.bufnr), dir .. '/repo/tasks.lua')
    t.eq({ item.lnum, item.text }, { 3, 'Writer entry point' })
    vim.cmd.cclose()
  end)

  t.it('pins the given target for the tab', function()
    actions.pin('%7')
    t.eq(agent.pinned(0), '%7')
  end)

  t.it('scaffolds a project, confirming repo:', function()
    local home = real_tmpdir()
    local work = home .. '/work'
    vim.fn.mkdir(home .. '/projects', 'p')
    vim.fn.mkdir(work, 'p')
    vim.system({ 'git', 'init', '-q', '-b', 'trunk', work }):wait()
    local real_home, real_input = vim.env.HOME, vim.ui.input
    local prompts = {}
    vim.env.HOME = home
    vim.ui.input = function(opts, on_confirm)
      table.insert(prompts, opts)
      on_confirm(#prompts == 1 and 'idea' or opts.default)
    end
    vim.cmd.cd(vim.fn.fnameescape(work))
    actions.project()
    vim.ui.input, vim.env.HOME = real_input, real_home
    t.eq(errors(), {})
    t.eq(prompts[2].default, work)
    t.eq(vim.fn.readfile(home .. '/projects/idea/_index.md'), { '---', 'repo: ~/work', 'branches:', '  - trunk', '---', '# idea' })
    t.eq(vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0)), home .. '/projects/idea/changes/idea/proposal.md')
  end)

  t.it('reuses a project with an index without asking for repo:', function()
    local home = real_tmpdir()
    write(home .. '/projects/kept/_index.md', { '---', 'repo: ~/old', '---', '# kept' })
    local real_home, real_input = vim.env.HOME, vim.ui.input
    local prompts = {}
    vim.env.HOME = home
    vim.ui.input = function(opts, on_confirm)
      table.insert(prompts, opts)
      on_confirm('kept')
    end
    vim.cmd.cd(vim.fn.fnameescape(home))
    actions.project()
    vim.ui.input, vim.env.HOME = real_input, real_home
    t.eq(errors(), {})
    t.eq(#prompts, 1)
    t.eq(vim.uv.fs_realpath(vim.fn.getcwd()), home .. '/projects/kept')
    t.eq(vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0)), home .. '/projects/kept/_index.md')
  end)

  t.it('reports errors from the command instead of raising', function()
    local file = real_tmpdir() .. '/plain.txt'
    write(file, { 'nothing' })
    edit(file, 1)
    vim.cmd('AgentWorkflow pair')
    t.eq(errors(), { 'agent_workflow: no task under the cursor' })
  end)

  t.it('completes subcommands', function()
    t.eq(vim.fn.getcompletion('AgentWorkflow fa', 'cmdline'), { 'factory', 'factory_ask' })
  end)

  t.it('lints with vale, or says it is missing', function()
    t.truthy(vim.tbl_contains(workflow.subcommands(), 'lint'), 'lint subcommand')
    local real = vim.fn.executable
    vim.fn.executable = function() return 0 end
    actions.lint()
    vim.fn.executable = real
    t.eq(errors(), {})
  end)

  t.it('maps the ,a keys in setup', function()
    workflow.setup({ notify = false })
    t.truthy(vim.fn.maparg('<leader>aF', 'n') ~= '', 'factory_ask mapped')
    t.eq(vim.fn.maparg('<leader>ap', 'n', false, true).desc, 'Agent workflow: project')
    t.eq(vim.fn.maparg('<leader>al', 'n', false, true).desc, 'Agent workflow: lint')
  end)
end)
