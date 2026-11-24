local M = {}

local function list_item(line)
  return line:match('^%s*[-*]%s+(.*)$') or line:match('^%s*%d+[.)]%s+(.*)$')
end

local function resolve(target, base_dir)
  local path = vim.uri_decode(target)
  if vim.startswith(path, '~/') then
    path = vim.env.HOME .. path:sub(2)
  elseif not vim.startswith(path, '/') then
    path = vim.fs.joinpath(base_dir, path)
  end
  return vim.fs.normalize(path)
end

local function parse_step(item, base_dir)
  local label, target, text = item:match('^%[([^%]]*)%]%(([^)%s]+)[^)]*%)%s*(.*)$')
  if not label then
    return nil
  end
  local path, anchor = target:match('^([^#]*)#?(.*)$')
  local lnum, end_lnum = anchor:match('^L(%d+)%-L?(%d+)$')
  lnum = lnum or anchor:match('^L(%d+)$')
  return {
    path = resolve(path, base_dir),
    lnum = tonumber(lnum) or 1,
    end_lnum = tonumber(end_lnum),
    label = label,
    text = vim.trim(text),
  }
end

function M.parse(lines, base_dir)
  local tours, current = {}, nil
  for lnum, line in ipairs(lines) do
    local title = line:match('^#+%s+Tour:%s*(.-)%s*$')
    if title and title ~= '' then
      current = { title = title, line = lnum, steps = {} }
      table.insert(tours, current)
    elseif current then
      local item = list_item(line)
      if line:match('^#') or (not item and line:match('%S')) then
        current = nil
      else
        local step = item and parse_step(item, base_dir)
        if step then
          table.insert(current.steps, step)
        end
      end
    end
  end
  return tours
end

function M.for_task(tours, task)
  local found
  for _, tour in ipairs(tours) do
    if tour.title == task.title then
      found = tour
    end
  end
  return found
end

function M.to_quickfix(tour)
  return vim.tbl_map(function(step)
    return { filename = step.path, lnum = step.lnum, col = 1, end_lnum = step.end_lnum, text = step.text }
  end, tour.steps)
end

return M
