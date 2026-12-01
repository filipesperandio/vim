local M = {}

local PIN = 'agent_workflow_target'

local factory_spawned = {}

function M.kind_of(command)
  if type(command) ~= 'string' then
    return nil
  end
  local name = vim.fs.basename(command)
  if name == 'claude' or name:match('^%d+%.%d+%.%d+$') then
    return 'claude'
  end
  if name == 'codex' then
    return 'codex'
  end
end

local function last_of(agents, kind, exclude)
  for i = #agents, 1, -1 do
    local agent = agents[i]
    if agent.kind == kind and not exclude[agent.id] then
      return agent
    end
  end
end

function M.pick(agents, opts)
  local exclude = (opts or {}).exclude or {}
  return last_of(agents, 'claude', exclude) or last_of(agents, 'codex', exclude)
end

function M.factory_targets(tasks)
  local targets = vim.deepcopy(factory_spawned)
  for _, task in ipairs(tasks or {}) do
    local meta = task.meta or {}
    if meta.mode == 'factory' and meta.target then
      targets[meta.target] = true
    end
  end
  return targets
end

function M.pinned(tabpage)
  return vim.t[tabpage or 0][PIN]
end

function M.pin(target, tabpage)
  vim.t[tabpage or 0][PIN] = target
end

function M.unpin(tabpage)
  vim.t[tabpage or 0][PIN] = nil
end

local function base_command(kind, resume)
  if kind == 'codex' then
    return resume and { 'codex', 'resume', resume } or { 'codex' }
  end
  return resume and { 'claude', '--resume', resume } or { 'claude' }
end

function M.command(kind, opts)
  opts = opts or {}
  local cmd = base_command(kind, opts.resume)
  if opts.prompt then
    table.insert(cmd, opts.prompt)
  end
  return cmd
end

function M.spawn(adapter, opts)
  local kind = opts.kind or 'claude'
  local agent = adapter.split(opts.cwd, M.command(kind, { resume = opts.resume, prompt = opts.prompt }), {
    env = { AGENT_WORKFLOW_NVIM = vim.v.servername },
  })
  agent.kind = agent.kind or kind
  require('agent_workflow.feedback').ok('agent_workflow: started ' .. M.label(agent))
  return agent
end

local function project_tasks(ctx)
  local tasks = require('agent_workflow.tasks')
  local paths = {}
  if ctx.project then
    for _, change in ipairs(require('agent_workflow.project').changes(ctx.project)) do
      paths[change.tasks_path] = true
    end
  end
  if ctx.tasks_path then
    paths[ctx.tasks_path] = true
  end
  local all = {}
  for path in pairs(paths) do
    if vim.uv.fs_stat(path) then
      vim.list_extend(all, tasks.read(path))
    end
  end
  return all
end

local function home_dir(ctx)
  local project = ctx.project
  return project and (project.index and project.index.repo or project.dir) or vim.fn.getcwd()
end

local function require_adapter(ctx)
  if not ctx.adapter then
    error('agent_workflow: not inside tmux or Rex', 0)
  end
  return ctx.adapter
end

function M.for_pair(ctx, opts)
  opts = opts or {}
  local adapter = require_adapter(ctx)
  local agents = adapter.list_agents()
  local pinned = M.pinned(ctx.tabpage)
  for _, agent in ipairs(agents) do
    if agent.id == pinned then
      return agent, false
    end
  end
  local found = M.pick(agents, { exclude = M.factory_targets(project_tasks(ctx)) })
  if found then
    return found, false
  end
  local spawned = M.spawn(adapter, { cwd = home_dir(ctx), kind = 'claude', prompt = opts.prompt })
  M.pin(spawned.id, ctx.tabpage)
  return spawned, true
end

function M.for_factory(ctx, opts)
  opts = opts or {}
  local spawned = M.spawn(require_adapter(ctx), {
    kind = opts.kind or 'claude',
    cwd = opts.cwd or home_dir(ctx),
    prompt = opts.prompt,
    resume = opts.resume,
  })
  factory_spawned[spawned.id] = true
  return spawned
end

function M.forget_factories()
  factory_spawned = {}
end

-- The pane part of the id an agent signs its questions with: tmux `%12` -> `12`, Rex block -> last 6 chars.
function M.short_id(target)
  if vim.startswith(target, '%') then
    return target:sub(2)
  end
  return target:sub(-6)
end

function M.by_question_id(adapter, id)
  local suffix = id:match('%-([%w]+)$')
  for _, candidate in ipairs(adapter.list_agents()) do
    if M.short_id(candidate.id) == suffix then
      return candidate
    end
  end
  return nil
end

function M.label(agent)
  return string.format('%s-%s', agent.kind or 'agent', M.short_id(agent.id))
end

function M.send(adapter, agent, text)
  adapter.send(agent.id, text, { submit = true })
  require('agent_workflow.feedback').ok('agent_workflow: sent to ' .. M.label(agent))
end

return M
