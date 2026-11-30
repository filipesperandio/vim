local tasks = require('agent_workflow.tasks')

local M = {}

local cache = {}

function M.levels(lines)
  local levels = {}
  for i = 1, #lines do
    levels[i] = '0'
  end
  for _, task in ipairs(tasks.parse(lines)) do
    if task.last_line > task.line then
      levels[task.line] = '>1'
      for i = task.line + 1, task.last_line do
        levels[i] = '1'
      end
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
    for _, task in ipairs(tasks.parse(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))) do
      if task.status == 'DONE' and task.last_line > task.line then
        vim.cmd(task.line .. 'foldclose')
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
