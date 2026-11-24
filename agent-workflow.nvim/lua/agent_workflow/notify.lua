local tasks = require('agent_workflow.tasks')

local M = {}

local DEBOUNCE_MS = 200
local ANNOUNCED = { PENDING = true, DONE = true }

local watched = {}
local streams = {}

local function report_errors(fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      vim.notify(tostring(err), vim.log.levels.ERROR)
    end
  end
end

function M.transitions(old_tasks, new_tasks)
  local old_status = {}
  for _, task in ipairs(old_tasks or {}) do
    old_status[task.title] = { status = task.status }
  end
  local changes = {}
  for _, task in ipairs(new_tasks or {}) do
    local from = (old_status[task.title] or {}).status
    if from ~= task.status then
      table.insert(changes, { task = task, from = from, to = task.status })
    end
  end
  return changes
end

function M.watch(path, on_change)
  local handle = assert(vim.uv.new_fs_event())
  local timer = assert(vim.uv.new_timer())
  local name = vim.fs.basename(path)
  local stopped = false

  local function settle()
    if not stopped and vim.uv.fs_stat(path) then
      on_change(path)
    end
  end

  handle:start(vim.fs.dirname(path), {}, function(err, filename)
    if err or (filename and vim.fs.basename(filename) ~= name) then
      return
    end
    timer:stop()
    timer:start(DEBOUNCE_MS, 0, vim.schedule_wrap(settle))
  end)

  return {
    stop = function()
      stopped = true
      timer:stop()
      handle:stop()
      if not timer:is_closing() then timer:close() end
      if not handle:is_closing() then handle:close() end
    end,
  }
end

local function reload(path)
  local bufnr = vim.fn.bufnr(path)
  if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) then
    vim.bo[bufnr].autoread = true
    vim.cmd.checktime(tostring(bufnr))
  end
end

local function refresh_status(path)
  local project = require('agent_workflow.project').find(path)
  if project then
    require('agent_workflow.status').refresh(project)
  end
end

local function on_tasks_change(path)
  reload(path)
  local current = tasks.read(path)
  for _, change in ipairs(M.transitions(watched[path].tasks, current)) do
    if ANNOUNCED[change.to] then
      vim.notify(string.format('%s: %s', change.task.title, change.to), vim.log.levels.INFO)
    end
  end
  watched[path].tasks = current
  refresh_status(path)
end

function M.watch_tasks(path)
  path = vim.fs.normalize(path)
  if watched[path] then
    return
  end
  watched[path] = { tasks = tasks.read(path) }
  watched[path].watcher = M.watch(path, report_errors(on_tasks_change))
end

local function lookup(known_targets, target)
  local known = type(known_targets) == 'function' and known_targets() or known_targets
  local label = known and known[target]
  if label then
    return type(label) == 'string' and label or target
  end
end

function M.follow_rex(adapter, known_targets)
  if not (adapter.supports and adapter.supports.events) then
    return nil
  end
  local stream = adapter.events(function(event)
    if event.state ~= 'blocked' and event.state ~= 'error' then
      return
    end
    local label = lookup(known_targets, event.target)
    if label then
      local level = event.state == 'error' and vim.log.levels.ERROR or vim.log.levels.WARN
      vim.notify(string.format('%s: %s', label, event.state), level)
    end
  end)
  if stream then
    table.insert(streams, stream)
  end
  return stream
end

local function normalize(source, payload)
  if source == 'codex' then
    return {
      source = source,
      event = payload.type,
      session_id = payload['thread-id'] or payload['session-id'] or payload.session_id,
      message = payload['last-assistant-message'],
      cwd = payload.cwd,
    }
  end
  return {
    source = source,
    event = payload.hook_event_name,
    session_id = payload.session_id,
    message = payload.message,
    cwd = payload.cwd,
  }
end

local function watched_tasks()
  local found = {}
  for path in pairs(watched) do
    for _, task in ipairs(tasks.read(path)) do
      table.insert(found, { path = path, task = task })
    end
  end
  return found
end

local function task_with_session(session_id)
  for _, entry in ipairs(watched_tasks()) do
    if entry.task.meta.session == session_id then
      return entry.task
    end
  end
end

local function open_task_on(target)
  local match
  for _, entry in ipairs(watched_tasks()) do
    if entry.task.meta.target == target and entry.task.status ~= 'DONE' then
      match = entry
    end
  end
  return match
end

local function record_session(event, target)
  local entry = open_task_on(target)
  if entry and entry.task.meta.session ~= event.session_id then
    tasks.update_file(entry.path, entry.task.line, { meta = { session = event.session_id } })
  end
end

local function summary(text)
  local line = vim.trim((text or ''):match('[^\n]*'))
  if #line > 200 then
    line = line:sub(1, 197) .. '...'
  end
  return line
end

local function announce(event)
  local message = summary(event.message)
  if message == '' then
    message = event.event or 'event'
  end
  local task = event.session_id and task_with_session(event.session_id)
  vim.notify(string.format('%s: %s', task and task.title or event.source, message), vim.log.levels.INFO)
end

function M.on_hook(source, raw_json, target)
  local ok, payload = pcall(vim.json.decode, raw_json or '')
  if not ok or type(payload) ~= 'table' then
    return 'ok'
  end
  local event = normalize(source, payload)
  vim.schedule(report_errors(function()
    if event.session_id and target and target ~= '' then
      record_session(event, target)
    end
    if event.event ~= 'SessionStart' then
      announce(event)
    end
  end))
  return 'ok'
end

function M.known_targets()
  local known = {}
  for _, entry in ipairs(watched_tasks()) do
    local target = entry.task.meta.target
    if target and entry.task.status ~= 'DONE' then
      known[target] = entry.task.title
    end
  end
  return known
end

function M.stop_all()
  for _, entry in pairs(watched) do
    if entry.watcher then
      entry.watcher.stop()
    end
  end
  for _, stream in ipairs(streams) do
    stream.stop()
  end
  watched = {}
  streams = {}
end

return M
