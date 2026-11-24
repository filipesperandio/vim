local project = require('agent_workflow.project')
local tasks = require('agent_workflow.tasks')

local M = {}

local ORDER = { PENDING = 1, IN_PROGRESS = 2, START = 3, NONE = 4 }
local LABELS = { { 'PENDING', 'P' }, { 'IN_PROGRESS', 'I' }, { 'START', 'S' } }

local counts_by_dir = {}
local project_by_location = {}

local function is_done(task)
  return task.status == 'DONE' or task.checked
end

function M.counts(list)
  local counts = { START = 0, IN_PROGRESS = 0, PENDING = 0, DONE = 0, NONE = 0 }
  for _, task in ipairs(list) do
    local key = task.status or (task.checked and 'DONE') or 'NONE'
    counts[key] = counts[key] + 1
  end
  return counts
end

function M.open_items(tasks_by_path)
  local entries = {}
  for path, list in pairs(tasks_by_path) do
    for _, task in ipairs(list) do
      if not is_done(task) then
        table.insert(entries, { path = path, task = task, rank = ORDER[task.status or 'NONE'] })
      end
    end
  end
  table.sort(entries, function(a, b)
    if a.rank ~= b.rank then
      return a.rank < b.rank
    end
    if a.path ~= b.path then
      return a.path < b.path
    end
    return a.task.line < b.task.line
  end)
  return vim.tbl_map(function(entry)
    local task = entry.task
    local text = task.status and (task.status .. ' ' .. task.title) or task.title
    return { filename = entry.path, lnum = task.line, col = 1, text = text }
  end, entries)
end

local function project_tasks(found)
  local all = {}
  for _, change in ipairs(project.changes(found)) do
    if vim.fn.filereadable(change.tasks_path) == 1 then
      vim.list_extend(all, tasks.read(change.tasks_path))
    end
  end
  return all
end

local function cache_key(found)
  return vim.uv.fs_realpath(found.dir) or found.dir
end

local function count(found)
  counts_by_dir[cache_key(found)] = M.counts(project_tasks(found))
  for location, cached in pairs(project_by_location) do
    if cached == false then
      project_by_location[location] = nil
    end
  end
end

function M.refresh(found)
  count(found)
  vim.cmd('redrawstatus!')
end

local function current_project()
  local name = vim.api.nvim_buf_get_name(0)
  local location = name ~= '' and name or vim.fn.getcwd()
  if project_by_location[location] == nil then
    local found = project.find(location)
    project_by_location[location] = found or false
  end
  return project_by_location[location] or nil
end

local function format(counts)
  local parts = {}
  for _, label in ipairs(LABELS) do
    local n = counts[label[1]]
    if n > 0 then
      table.insert(parts, label[2] .. n)
    end
  end
  return table.concat(parts, ' ')
end

local function render()
  local found = current_project()
  if not found then
    return ''
  end
  if not counts_by_dir[cache_key(found)] then
    count(found)
  end
  return format(counts_by_dir[cache_key(found)])
end

function M.statusline()
  local ok, text = pcall(render)
  return ok and text or ''
end

local COMPONENT = "%{v:lua.require'agent_workflow'.statusline()}"

function M.install()
  local line = vim.go.statusline
  if line:find(COMPONENT, 1, true) then
    return
  end
  if line == '' then
    line = '%<%f %h%w%m%r%=%-14.(%l,%c%V%) %P'
  end
  local at = line:find('%=', 1, true)
  if at then
    vim.go.statusline = line:sub(1, at + 1) .. COMPONENT .. ' ' .. line:sub(at + 2)
  else
    vim.go.statusline = line .. ' ' .. COMPONENT
  end
end

return M
