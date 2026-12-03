local agent = require('agent_workflow.agent')
local notes = require('agent_workflow.notes')
local notify = require('agent_workflow.notify')
local project = require('agent_workflow.project')
local prompts = require('agent_workflow.prompts')
local status = require('agent_workflow.status')
local tasks = require('agent_workflow.tasks')
local terminal = require('agent_workflow.terminal')
local tour = require('agent_workflow.tour')

local M = {}

local function runner()
  return require('agent_workflow.runner').default
end

local function config()
  return require('agent_workflow').config()
end

local function fail(message)
  error('agent_workflow: ' .. message, 0)
end

local function guard(fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      vim.notify(tostring(err), vim.log.levels.ERROR)
    end
  end
end

local function real(path)
  return vim.uv.fs_realpath(path) or vim.fs.normalize(path)
end

local function inside(path, dir)
  path, dir = real(path), real(dir)
  return path == dir or vim.startswith(path, dir .. '/')
end

function M.context()
  local bufnr = vim.api.nvim_get_current_buf()
  local winid = vim.api.nvim_get_current_win()
  local name = vim.api.nvim_buf_get_name(bufnr)
  local ctx = {
    bufnr = bufnr,
    winid = winid,
    tabpage = vim.api.nvim_get_current_tabpage(),
    path = name ~= '' and vim.fs.normalize(name) or nil,
    lnum = vim.api.nvim_win_get_cursor(winid)[1],
    adapter = terminal.detect(nil, runner()),
  }
  ctx.project = project.find(ctx.path or vim.fn.getcwd())
  ctx.change_dir = ctx.path and ctx.path:match('^(.*/changes/[^/]+)/[^/]+$')
  if ctx.path and vim.fs.basename(ctx.path) == 'tasks.md' then
    ctx.tasks_path = ctx.path
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    ctx.task = tasks.within(lines, tasks.parse(lines), ctx.lnum)
  end
  return ctx
end

local function require_task(ctx)
  return ctx.task or fail('no task under the cursor')
end

local function require_adapter(ctx)
  return ctx.adapter or fail('not inside tmux or Rex')
end

local function require_project(ctx)
  return ctx.project or fail('not inside a project')
end

local function set_quickfix(title, items, empty)
  if #items == 0 then
    vim.notify(empty, vim.log.levels.INFO)
    return
  end
  vim.fn.setqflist({}, ' ', { title = title, items = items })
  vim.cmd.copen()
end

local function save(ctx)
  if not require('agent_workflow.merge').save(ctx.bufnr) then
    fail("the buffer conflicts with the agent's change; resolve the markers first")
  end
end

local function listed(adapter, target)
  for _, candidate in ipairs(adapter.list_agents()) do
    if candidate.id == target then
      return candidate
    end
  end
end

local function send_to_pair(ctx, build)
  require_adapter(ctx)
  local target, spawned = agent.for_pair(ctx, { prompt = build('claude') })
  if not spawned then
    agent.send(ctx.adapter, target, build(target.kind))
  end
  return target
end

local function expand_home(path)
  if path == '~' or vim.startswith(path, '~/') then
    return vim.env.HOME .. path:sub(2)
  end
  return path
end

local function worktree_dir(ctx, task)
  local worktree = task.meta.worktree
  if not worktree then
    return nil
  end
  worktree = expand_home(worktree)
  if not vim.startswith(worktree, '/') then
    worktree = vim.fs.joinpath(vim.fs.dirname(ctx.tasks_path), worktree)
  end
  return vim.fs.normalize(worktree)
end

local function home_dir(ctx)
  local found = ctx.project
  return found and (found.index.repo or found.dir) or vim.fs.dirname(ctx.tasks_path)
end

local RECENT_PROJECTS = 5
local NEW_PROJECT = 'New project…'

function M.project()
  local cwd = vim.fn.getcwd()
  local root, exists = project.find_root(cwd, vim.env.HOME)
  local repo = project.repo_of(cwd, runner())
  local branch = repo and project.branch_of(cwd, runner())

  local function create(name, chosen_repo)
    if not exists then
      project.create_root(root, runner())
    end
    local created = project.scaffold(root, name, { repo = chosen_repo, branch = branch })
    vim.cmd.tcd(vim.fn.fnameescape(created.dir))
    vim.cmd.edit(vim.fn.fnameescape(created.entry))
  end

  local function ask_name()
    vim.ui.input({ prompt = 'Project name: ' }, guard(function(name)
      name = name and vim.trim(name) or ''
      if name == '' then
        return
      end
      if project.has_index(root, name) or (repo and inside(root, repo)) then
        return create(name, nil)
      end
      vim.ui.input({ prompt = 'repo: ', default = repo or '' }, guard(function(answer)
        if answer == nil then
          return
        end
        answer = vim.trim(answer)
        create(name, answer ~= '' and vim.fs.normalize(expand_home(answer)) or nil)
      end))
    end))
  end

  local recent = exists and project.recent(root, RECENT_PROJECTS) or {}
  if #recent == 0 then
    return ask_name()
  end
  vim.ui.select(vim.list_extend(recent, { NEW_PROJECT }), { prompt = 'Project' }, guard(function(choice)
    if choice == NEW_PROJECT then
      ask_name()
    elseif choice then
      create(choice, nil)
    end
  end))
end

local function paragraph(bufnr, lnum)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local function blank(i) return vim.trim(lines[i] or '') == '' end
  if blank(lnum) then
    return lnum, lnum
  end
  local from, to = lnum, lnum
  while from > 1 and not blank(from - 1) do from = from - 1 end
  while to < #lines and not blank(to + 1) do to = to + 1 end
  return from, to
end

local function pair_on_task(ctx, task)
  save(ctx)
  local target = send_to_pair(ctx, function(kind)
    return prompts.pair({ tasks_path = ctx.tasks_path, task = task, kind = kind })
  end)
  if task.meta.mode ~= 'factory' then
    tasks.update_file(ctx.tasks_path, task, { meta = { mode = 'pair', target = target.id, agent = target.kind } })
  end
end

local function ask_about(ctx, from, to)
  require_adapter(ctx)
  if not ctx.path then
    fail('save the buffer to a file first')
  end
  vim.ui.input({ prompt = 'Ask the agent (empty: act on the text): ' }, guard(function(request)
    if request == nil then
      return
    end
    save(ctx)
    send_to_pair(ctx, function(kind)
      return prompts.ask({ path = ctx.path, from = from, to = to, request = request, kind = kind })
    end)
  end))
end

function M.pair(range)
  local ctx = M.context()
  if range and range.from then
    return ask_about(ctx, math.min(range.from, range.to), math.max(range.from, range.to))
  end
  if ctx.task then
    return pair_on_task(ctx, ctx.task)
  end
  ask_about(ctx, paragraph(ctx.bufnr, ctx.lnum))
end

local function mark_change_started(tasks_path, spawned)
  if not vim.uv.fs_stat(tasks_path) then
    return
  end
  local count = #tasks.read_disk(tasks_path)
  for index = 1, count do
    local task = tasks.read_disk(tasks_path)[index]
    if task and task.status ~= 'DONE' then
      tasks.update_file(tasks_path, task, {
        status = 'START',
        meta = { mode = 'factory', target = spawned.id, agent = spawned.kind, session = false },
      })
    end
  end
  notify.watch_tasks(tasks_path)
end

local function start_factory(ctx, choice)
  local function spawn(prompt)
    return agent.for_factory(ctx, { kind = choice.kind, cwd = home_dir(ctx), prompt = prompt })
  end
  if ctx.change_dir then
    save(ctx)
    local spawned = spawn(prompts.factory_change({ change_dir = ctx.change_dir, kind = choice.kind, ultra_code = choice.ultra_code }))
    mark_change_started(vim.fs.joinpath(ctx.change_dir, 'tasks.md'), spawned)
    return
  end
  vim.ui.input({ prompt = 'Factory request: ' }, guard(function(request)
    if request == nil or vim.trim(request) == '' then
      return
    end
    save(ctx)
    spawn(prompts.factory_request({
      request = request, path = ctx.path or vim.fn.getcwd(), lnum = ctx.lnum, kind = choice.kind, ultra_code = choice.ultra_code,
    }))
  end))
end

local function factory_context()
  local ctx = M.context()
  require_adapter(ctx)
  return ctx
end

function M.factory()
  start_factory(factory_context(), { kind = config().agent, ultra_code = config().ultra_code })
end

function M.factory_ask()
  local ctx = factory_context()
  vim.ui.select({ 'claude', 'codex' }, { prompt = 'Agent' }, guard(function(kind)
    if not kind then
      return
    end
    if kind == 'codex' then
      return start_factory(ctx, { kind = kind, ultra_code = false })
    end
    vim.ui.select({ 'no', 'yes' }, { prompt = 'Use ultracode?' }, guard(function(answer)
      if answer then
        start_factory(ctx, { kind = kind, ultra_code = answer == 'yes' })
      end
    end))
  end))
end

function M.note()
  notes.open(vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win())
end

-- Restarts the task's recorded session (in its worktree when it still exists) and records the new target.
local function resume(ctx, task, prompt)
  local session = task.meta.session or fail('no session recorded on the task')
  if not session:match('^[%w][%w_%-]*$') then
    fail('invalid session id: ' .. session)
  end
  local worktree = worktree_dir(ctx, task)
  local opts = {
    cwd = worktree and vim.fn.isdirectory(worktree) == 1 and worktree or home_dir(ctx),
    kind = task.meta.agent or config().agent,
    resume = session,
  }
  opts.prompt = prompt and prompt(opts.kind)
  local resumed = task.meta.mode == 'factory' and agent.for_factory(ctx, opts) or agent.spawn(ctx.adapter, opts)
  tasks.update_file(ctx.tasks_path, task, { meta = { target = resumed.id } })
  return resumed
end

-- A note inside a task goes to the agent running that task, or resumes the task's session.
local function send_to_task(ctx, build)
  local task = ctx.task
  if not task then
    return false
  end
  local running = task.meta.target and listed(ctx.adapter, task.meta.target)
  if running then
    agent.send(ctx.adapter, running, build(running.kind))
    return true
  end
  if task.meta.session then
    resume(ctx, task, build)
    return true
  end
  return false
end

function M.resolve()
  local ctx = M.context()
  local note = notes.at(ctx.bufnr, ctx.lnum) or fail('no note under the cursor')
  require_adapter(ctx)
  save(ctx)
  local build = function(kind) return prompts.resolve_note(note, kind) end
  local question = notes.question_for(ctx.bufnr, note)
  local asker = question and agent.by_question_id(ctx.adapter, question.agent)
  if asker then
    agent.send(ctx.adapter, asker, build(asker.kind))
    return
  end
  if send_to_task(ctx, build) then
    return
  end
  if question then
    vim.notify(string.format('agent_workflow: %s is not running; sending to the pair agent', question.agent), vim.log.levels.WARN)
  end
  send_to_pair(ctx, build)
end

function M.resolve_file()
  local ctx = M.context()
  local path = ctx.path or fail('the buffer has no file')
  require_adapter(ctx)
  save(ctx)
  send_to_pair(ctx, function(kind) return prompts.resolve_file(path, kind) end)
end

function M.notes()
  local ctx = M.context()
  local dirs = ctx.project and { ctx.project.dir, ctx.project.index.repo } or { vim.fn.getcwd() }
  local items = notes.to_quickfix(notes.collect(dirs, runner()))
  set_quickfix('Agent notes', items, 'agent_workflow: no open notes')
end

function M.tour()
  local ctx = M.context()
  local task = require_task(ctx)
  local lines = vim.api.nvim_buf_get_lines(ctx.bufnr, 0, -1, false)
  local found = tour.for_task(tour.parse(lines, vim.fs.dirname(ctx.tasks_path)), task, lines)
  if not found then
    vim.notify('agent_workflow: no tour for ' .. task.title, vim.log.levels.INFO)
    return
  end
  set_quickfix(found.heading, tour.to_quickfix(found), 'agent_workflow: the tour has no steps')
end

function M.open()
  local ctx = M.context()
  local task = require_task(ctx)
  local adapter = require_adapter(ctx)
  local running = task.meta.target and listed(adapter, task.meta.target)
  if running then
    adapter.focus(running.id)
    return
  end
  save(ctx)
  resume(ctx, task)
end

function M.jump()
  local adapter = require_adapter(M.context())
  local target = require('agent_workflow.notify').last_target() or fail('no agent has sent a notice yet')
  adapter.focus(target)
end

function M.worktree()
  local ctx = M.context()
  local dir = worktree_dir(ctx, require_task(ctx)) or fail('no worktree recorded on the task')
  if vim.fn.isdirectory(dir) == 0 then
    fail('worktree not found: ' .. dir)
  end
  local escaped = vim.fn.fnameescape(dir)
  vim.cmd.tabnew()
  vim.cmd.tcd(escaped)
  vim.cmd.edit(escaped)
end

function M.lint()
  local vale = require('agent_workflow.vale')
  if not vale.available() then
    vim.notify('agent_workflow: vale is not installed; skipping the lint', vim.log.levels.INFO)
    return
  end
  if not vale.lint(0) then
    vim.notify('agent_workflow: vale only lints markdown inside a project (a folder with _index.md)', vim.log.levels.INFO)
  end
end

function M.status()
  local found = require_project(M.context())
  local by_path = {}
  for _, change in ipairs(project.changes(found)) do
    if vim.fn.filereadable(change.tasks_path) == 1 then
      by_path[change.tasks_path] = tasks.read(change.tasks_path)
    end
  end
  status.refresh(found)
  set_quickfix('Open tasks', status.open_items(by_path), 'agent_workflow: no open tasks')
end

function M.pin(target)
  local ctx = M.context()
  if target and target ~= '' then
    agent.pin(target, ctx.tabpage)
    vim.notify('agent_workflow: pinned ' .. target, vim.log.levels.INFO)
    return
  end
  local agents = require_adapter(ctx).list_agents()
  if #agents == 0 then
    fail('no agent in this tab')
  end
  vim.ui.select(agents, {
    prompt = 'Pin agent',
    format_item = function(item) return string.format('%s %s', item.kind, item.id) end,
  }, guard(function(choice)
    if choice then
      agent.pin(choice.id, ctx.tabpage)
    end
  end))
end

return M
