local tasks = require('agent_workflow.tasks')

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

-- A link target such as `../a.rb#L3-L9`: { path, lnum, end_lnum }.
function M.link(target, base_dir)
  local path, anchor = target:match('^([^#]*)#?(.*)$')
  local lnum, end_lnum = anchor:match('^L(%d+)%-L?(%d+)$')
  lnum = lnum or anchor:match('^L(%d+)$')
  return { path = resolve(path, base_dir), lnum = tonumber(lnum) or 1, end_lnum = tonumber(end_lnum) }
end

local function parse_step(item, base_dir)
  local label, target, text = item:match('^%[([^%]]*)%]%(<([^>]+)>[^)]*%)%s*(.*)$')
  if not label then
    label, target, text = item:match('^%[([^%]]*)%]%(([^)%s]+)[^)]*%)%s*(.*)$')
  end
  if not label then
    return nil
  end
  return vim.tbl_extend('force', M.link(target, base_dir), { label = label, text = vim.trim(text) })
end

local function ends_tour(line, item, tour)
  local paragraph = not item and line:match('^%S')
  return line:match('^%s*#') or line:match('^%s*[-*] %[[ xX]%] ') or (paragraph and #tour.steps > 0)
end

-- `## Tour: <task title>`, or a heading ending in "tour" such as `### PR #8623 tour`.
function M.heading(line)
  local text = line:match('^%s*#+%s+(.-)%s*$')
  local title = text and text:match('^Tour:%s*(.+)$')
  if title or (text and text:lower():match('tour$')) then
    return { heading = text, title = title or text }
  end
end

function M.parse(lines, base_dir)
  local tours, current, step = {}, nil, nil
  for lnum, line in ipairs(lines) do
    local head = M.heading(line)
    local item = list_item(line)
    if head then
      current, step = { title = head.title, heading = head.heading, line = lnum, steps = {} }, nil
      table.insert(tours, current)
    elseif current and ends_tour(line, item, current) then
      current, step = nil, nil
    elseif current and item then
      step = parse_step(item, base_dir)
      if step then
        table.insert(current.steps, step)
      end
    elseif step and line:match('%S') then
      step.text = vim.trim(step.text .. ' ' .. vim.trim(line))
    end
  end
  return tours
end

local function inside(tours, task, lines)
  local last, found = tasks.extent(lines, task), nil
  for _, tour in ipairs(tours) do
    if tour.line > task.line and tour.line <= last then
      found = tour
    end
  end
  return found
end

function M.for_task(tours, task, lines)
  local found = lines and inside(tours, task, lines)
  if found then
    return found
  end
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
