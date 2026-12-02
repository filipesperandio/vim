local tasks = require('agent_workflow.tasks')
local tour = require('agent_workflow.tour')

local M = {}

local cache = {}

local function tour_fold(lines, lnum, last, level, done)
  local stop = tasks.block_end(lines, lnum, function(line)
    return not line:match('^%s*#') and not tasks.parse_line(line)
  end)
  return { start = lnum, stop = math.min(stop, last), level = level, done = done }
end

local function add(folds, fold)
  if fold.stop > fold.start then
    table.insert(folds, fold)
  end
end

-- Task folds with their tours nested, then tours outside any task: { start, stop, level, done }.
function M.folds(lines)
  local folds, covered, done_titles = {}, {}, {}
  for _, task in ipairs(tasks.parse(lines)) do
    local done = task.status == 'DONE'
    done_titles[task.title] = done or nil
    local stop = tasks.extent(lines, task)
    add(folds, { start = task.line, stop = stop, level = 1, done = done })
    for lnum = task.line, stop do
      covered[lnum] = true
      if lnum > task.line and tour.heading(lines[lnum]) then
        add(folds, tour_fold(lines, lnum, stop, 2, done))
      end
    end
  end
  for lnum, line in ipairs(lines) do
    local head = not covered[lnum] and tour.heading(line)
    if head then
      add(folds, tour_fold(lines, lnum, #lines, 1, done_titles[head.title] == true))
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
    levels[fold.start] = '>' .. fold.level
    for i = fold.start + 1, fold.stop do
      levels[i] = tostring(fold.level)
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
    local folds = M.folds(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
    table.sort(folds, function(a, b) return a.level > b.level end)
    for _, fold in ipairs(folds) do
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
