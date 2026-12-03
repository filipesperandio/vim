local M = {}

M.STATUSES = { 'START', 'IN_PROGRESS', 'PENDING', 'DONE' }

local SEPARATOR = ' · '
local META_ORDER = { 'pr', 'mode', 'worktree', 'branch', 'target', 'agent', 'session' }
local META_RANK = {}
for rank, key in ipairs(META_ORDER) do
  META_RANK[key] = rank
end
local MODES = { pair = true, factory = true }
local is_status = {}
for _, status in ipairs(M.STATUSES) do
  is_status[status] = true
end

local function trim(text)
  return (text:gsub('^%s+', ''):gsub('%s+$', ''))
end

function M.parse_line(line)
  local indent, box, rest = line:match('^(%s*)[-*] %[([ xX])%] (.*)$')
  if not indent then
    return nil
  end
  local word, remainder = rest:match('^(%S+)%s*(.*)$')
  local status = word and is_status[word] and word or nil
  local text = status and remainder or rest
  local pr, title = text:match('^pr:%s*(%S+)%s+(.*)$')
  return {
    indent = indent,
    checked = box ~= ' ' or status == 'DONE',
    status = status,
    pr = pr,
    title = trim(title or text),
  }
end

local function is_meta(meta, keys)
  if MODES[meta.mode] then
    return true
  end
  for _, key in ipairs(keys) do
    if not META_RANK[key] or meta[key]:find('%s') then
      return false
    end
  end
  return true
end

local function parse_meta(line)
  local meta, keys = {}, {}
  for _, part in ipairs(vim.split(trim(line), SEPARATOR, { plain = true })) do
    local key, value = part:match('^([%w_]+):%s*(.-)%s*$')
    if not key or meta[key] then
      return nil
    end
    meta[key] = value
    table.insert(keys, key)
  end
  if not is_meta(meta, keys) then
    return nil
  end
  return meta, keys
end

local function is_child(line, indent)
  return line:match('%S') ~= nil and #line:match('^%s*') > #indent
end

local function parse_task(lines, lnum, head)
  local task = vim.tbl_extend('force', head, { line = lnum, last_line = lnum, meta = {}, meta_keys = {} })
  task.pr = nil
  local i = lnum + 1
  while lines[i] and is_child(lines[i], head.indent) and not M.parse_line(lines[i]) do
    local result = lines[i]:match('^%s+Result:%s*(.*)$')
    if result then
      if not task.result_line then
        task.result, task.result_line = trim(result), i
      end
    elseif not task.meta_line then
      local meta, keys = parse_meta(lines[i])
      if meta then
        task.meta, task.meta_keys, task.meta_line = meta, keys, i
      end
    end
    task.last_line = i
    i = i + 1
  end
  task.meta.pr = head.pr or task.meta.pr
  return task
end

function M.parse(lines)
  local tasks = {}
  for lnum, line in ipairs(lines) do
    local head = M.parse_line(line)
    if head then
      local task = parse_task(lines, lnum, head)
      task.index = #tasks + 1
      table.insert(tasks, task)
    end
  end
  return tasks
end

local function task_at(lines, line)
  for _, task in ipairs(M.parse(lines)) do
    if task.line == line then
      return task
    end
  end
  return nil
end

local function locate(lines, wanted)
  local found = task_at(lines, wanted.line)
  if found and found.title == wanted.title then
    return found
  end
  return M.find(M.parse(lines), { title = wanted.title })
end

-- Last line of the block that starts at `from`, stepping over empty lines.
function M.block_end(lines, from, belongs)
  local last = from
  for i = from + 1, #lines do
    if lines[i]:match('%S') then
      if not belongs(lines[i]) then
        break
      end
      last = i
    end
  end
  return last
end

-- Last line indented under the task, past empty lines (notes, tours).
function M.extent(lines, task)
  return M.block_end(lines, task.last_line, function(line)
    return #line:match('^%s*') > #task.indent and not M.parse_line(line)
  end)
end

function M.at(tasks, lnum)
  local found
  for _, task in ipairs(tasks) do
    if task.line <= lnum and lnum <= task.last_line then
      found = task
    end
  end
  return found
end

-- Like `at`, but a task also covers the notes and tours indented under it past empty lines.
function M.within(lines, tasks, lnum)
  local found
  for _, task in ipairs(tasks) do
    if task.line <= lnum and lnum <= M.extent(lines, task) then
      found = task
    end
  end
  return found
end

function M.find(tasks, query)
  for _, task in ipairs(tasks) do
    if (query.title == nil or task.title == query.title)
      and (query.session == nil or task.meta.session == query.session)
      and (query.target == nil or task.meta.target == query.target)
    then
      return task
    end
  end
  return nil
end

local function head_line(indent, bullet, checked, status, title, pr)
  local words = pr and ('pr: ' .. pr .. ' ' .. title) or title
  words = status and (status .. ' ' .. words) or words
  return string.format('%s%s [%s] %s', indent, bullet, checked and 'x' or ' ', words)
end

local function meta_text(meta, keys)
  local parts = {}
  for _, key in ipairs(keys) do
    table.insert(parts, key .. ': ' .. meta[key])
  end
  return table.concat(parts, SEPARATOR)
end

function M.render(task)
  local child = task.indent .. '  '
  local lines = { head_line(task.indent, '-', task.checked, task.status, task.title, task.meta.pr) }
  if #task.meta_keys > 0 then
    table.insert(lines, child .. meta_text(task.meta, task.meta_keys))
  end
  if task.result then
    table.insert(lines, child .. 'Result: ' .. task.result)
  end
  return lines
end

local function merge_meta(task, changes)
  local meta = vim.deepcopy(task.meta)
  local added = {}
  for key, value in pairs(changes) do
    if value and meta[key] == nil then
      table.insert(added, key)
    end
    meta[key] = value or nil
  end
  table.sort(added, function(a, b)
    local rank_a, rank_b = META_RANK[a] or #META_ORDER + 1, META_RANK[b] or #META_ORDER + 1
    if rank_a ~= rank_b then
      return rank_a < rank_b
    end
    return a < b
  end)
  local beside_agent = meta.session and meta.agent
  local keys = {}
  for _, key in ipairs(vim.list_extend(vim.deepcopy(task.meta_keys), added)) do
    if meta[key] ~= nil and key ~= 'pr' and not (beside_agent and key == 'session') then
      table.insert(keys, key)
    end
  end
  if beside_agent then
    table.insert(keys, vim.fn.index(keys, 'agent') + 2, 'session')
  end
  return meta, keys
end

local function leading(line)
  return line:match('^%s*')
end

local function child_indent(lines, task)
  if task.last_line > task.line then
    return leading(lines[task.line + 1])
  end
  return task.indent .. '  '
end

local function new_block(lines, task, changes)
  local block = vim.list_slice(lines, task.line, task.last_line)
  local child = child_indent(lines, task)
  local function at(lnum)
    return lnum - task.line + 1
  end

  local pr_on_meta_line = vim.tbl_contains(task.meta_keys, 'pr')
  if pr_on_meta_line and changes.meta == nil then
    changes = vim.tbl_extend('force', changes, { meta = {} })
  end
  local pr = task.meta.pr
  if changes.meta and changes.meta.pr ~= nil then
    pr = changes.meta.pr or nil
  end

  local status = changes.status
  if status == nil then
    status = task.status
  end
  if changes.status ~= nil or status == 'DONE' or pr ~= M.parse_line(block[1]).pr or pr_on_meta_line then
    local bullet = block[1]:match('^%s*([-*])')
    status = status or nil
    block[1] = head_line(task.indent, bullet, status == 'DONE', status, task.title, pr)
  end

  local appended = {}
  if changes.result ~= nil then
    local result = changes.result and ('Result: ' .. changes.result)
    if task.result_line then
      local i = at(task.result_line)
      block[i] = result and (leading(block[i]) .. result) or false
    elseif result then
      table.insert(appended, child .. result)
    end
  end

  local meta_line
  if changes.meta ~= nil then
    local meta, keys = merge_meta(task, changes.meta)
    local text = #keys > 0 and meta_text(meta, keys) or nil
    if task.meta_line then
      local i = at(task.meta_line)
      block[i] = text and (leading(block[i]) .. text) or false
    elseif text then
      meta_line = child .. text
    end
  end

  local result = { block[1], meta_line }
  for i = 2, #block do
    if block[i] then
      table.insert(result, block[i])
    end
  end
  return vim.list_extend(result, appended)
end

function M.update(lines, task, changes)
  local block = new_block(lines, task, changes)
  local new_lines = vim.list_slice(lines, 1, task.line - 1)
  vim.list_extend(new_lines, block)
  vim.list_extend(new_lines, lines, task.last_line + 1, #lines)

  return new_lines, task_at(new_lines, task.line)
end

local function same_file(a, b)
  if vim.fs.normalize(a) == vim.fs.normalize(b) then
    return true
  end
  local real_a, real_b = vim.uv.fs_realpath(a), vim.uv.fs_realpath(b)
  return real_a ~= nil and real_a == real_b
end

local function loaded_buffer(path)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(bufnr)
    if name ~= '' and vim.api.nvim_buf_is_loaded(bufnr) and same_file(name, path) then
      return bufnr
    end
  end
  return nil
end

local function read_file(path)
  if vim.fn.filereadable(path) ~= 1 then
    error('tasks: cannot read ' .. path, 0)
  end
  return vim.fn.readfile(path)
end

function M.read(path)
  local bufnr = loaded_buffer(path)
  if bufnr and vim.bo[bufnr].modified then
    return M.parse(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
  end
  return M.parse(read_file(path))
end

function M.read_disk(path)
  return M.parse(read_file(path))
end

local function task_at_line(lines, line, where)
  return task_at(lines, line) or error(string.format('tasks: no task at %s:%d', where, line), 0)
end

local function located(lines, wanted, where)
  return locate(lines, wanted) or error(string.format('tasks: no task "%s" in %s', wanted.title, where), 0)
end

function M.update_buffer(bufnr, line, changes)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local task = task_at_line(lines, line, vim.api.nvim_buf_get_name(bufnr))
  local new_lines, new_task = M.update(lines, task, changes)
  local block = vim.list_slice(new_lines, new_task.line, new_task.last_line)
  vim.api.nvim_buf_set_lines(bufnr, task.line - 1, task.last_line, false, block)
  return new_task
end

local function reload(path)
  local bufnr = loaded_buffer(path)
  if bufnr and not vim.bo[bufnr].modified then
    vim.api.nvim_buf_call(bufnr, function() vim.cmd('silent! edit!') end)
  end
end

function M.update_file(path, task, changes)
  local lines = read_file(path)
  local new_lines, new_task = M.update(lines, located(lines, task, path), changes)
  vim.fn.writefile(new_lines, path)
  reload(path)
  return new_task
end

return M
