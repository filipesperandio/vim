local tour = require('agent_workflow.tour')

local M = {}

local PATTERNS = { '()%[[^%]]*%]%(<([^>]+)>[^)]*%)()', '()%[[^%]]*%]%(([^)%s]+)[^)]*%)()' }

-- The file link in `line` that spans 1-based `col`: { path, lnum, end_lnum }, or nil.
function M.at(line, col, base_dir)
  for _, pattern in ipairs(PATTERNS) do
    for from, target, to in line:gmatch(pattern) do
      if from <= col and col < to then
        if target:match('^%a[%w+.-]*://') or target:match('^mailto:') then
          return nil
        end
        return tour.link(target, base_dir)
      end
    end
  end
  return nil
end

function M.follow()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  local base_dir = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
  local link = M.at(line, col, base_dir)
  if not link then
    vim.cmd('normal! gf')
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(link.path))
  local last = vim.api.nvim_buf_line_count(0)
  vim.api.nvim_win_set_cursor(0, { math.min(link.lnum, last), 0 })
end

return M
