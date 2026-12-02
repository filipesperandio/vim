local tasks = require('agent_workflow.tasks')

local M = {}

local cache = {}

local TOUR = '^#+%s+Tour:%s*(.-)%s*$'

-- Last line of the block that starts at `from`, stepping over empty lines.
local function block_end(lines, from, belongs)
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

local function task_fold(lines, task)
  local stop = block_end(lines, task.last_line, function(line)
    return #line:match('^%s*') > #task.indent and not tasks.parse_line(line)
  end)
  return { start = task.line, stop = stop, done = task.status == 'DONE' }
end

local function tour_fold(lines, lnum, done_titles)
  local title = lines[lnum]:match(TOUR)
  local stop = block_end(lines, lnum, function(line)
    return not line:match('^%s*#') and not tasks.parse_line(line)
  end)
  return { start = lnum, stop = stop, done = done_titles[title] == true }
end

-- Task folds, then top-level tour folds: { start, stop, done }.
function M.folds(lines)
  local folds, covered, done_titles = {}, {}, {}
  for _, task in ipairs(tasks.parse(lines)) do
    done_titles[task.title] = task.status == 'DONE' or nil
    local fold = task_fold(lines, task)
    if fold.stop > fold.start then
      table.insert(folds, fold)
      for i = fold.start, fold.stop do
        covered[i] = true
      end
    end
  end
  for lnum, line in ipairs(lines) do
    if not covered[lnum] and line:match(TOUR) then
      local fold = tour_fold(lines, lnum, done_titles)
      if fold.stop > fold.start then
        table.insert(folds, fold)
      end
    end
  end
  return folds
end

function M.levels(lines)
  local levels = {}
  for i = 1, #lines do
    levels[i] = '0'
  end
  for _, fold in ipairs(M.folds(lines)) do
    levels[fold.start] = '>1'
    for i = fold.start + 1, fold.stop do
      levels[i] = '1'
    end
  end
  return levels
end

function M.expr()
  local bufnr = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(bufnr)
  local entry = cache[bufnr]
  if not entry or entry.tick ~= tick then
    entry = { tick = tick, levels = M.levels(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) }
    cache[bufnr] = entry
  end
  return entry.levels[vim.v.lnum] or '0'
end

local function close_done(bufnr, winid)
  vim.api.nvim_win_call(winid, function()
    for _, fold in ipairs(M.folds(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))) do
      if fold.done then
        vim.cmd(fold.start .. 'foldclose')
      end
    end
  end)
end

function M.attach(bufnr, winid)
  local wo = vim.wo[winid][0]
  wo.foldmethod = 'expr'
  wo.foldexpr = "v:lua.require'agent_workflow.fold'.expr()"
  wo.foldtext = ''
  wo.foldlevel = 99
  wo.foldenable = true
  close_done(bufnr, winid)
end

function M.detach(bufnr)
  cache[bufnr] = nil
end

return M
