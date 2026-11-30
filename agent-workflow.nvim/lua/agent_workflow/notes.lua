local M = {}

local FALLBACK_LEADERS = { '<!--', '/*', '//', '--', '#', '"', ';', '*' }
local KINDS = { ['>>'] = 'mine', ['<<'] = 'agent' }
local PLAIN_FILETYPES = { markdown = true, text = true, [''] = true }
local SEARCH = [[^\s*(\S{1,4}\s*)?(>>|<<|[A-Za-z][A-Za-z0-9]*-[A-Za-z0-9]+ >(>>)?)( |$)]]

local function split_commentstring(commentstring)
  local left, right = (commentstring or ''):match('^(.-)%%s(.-)$')
  return left or '', right or ''
end

local function leaders(commentstring)
  local own = vim.trim(split_commentstring(commentstring))
  local list = own ~= '' and { own } or {}
  vim.list_extend(list, FALLBACK_LEADERS)
  table.sort(list, function(a, b) return #a > #b end)
  return list
end

local function ends_marker(line, after)
  local char = line:sub(after, after)
  return char == ' ' or char == ''
end

-- `>>` is the user and `claude-12 >>>` an agent; `claude-12 >` and `<<` are older agent forms.
local function marker_at(line, start)
  local marker = line:sub(start, start + 1)
  if KINDS[marker] and ends_marker(line, start + 2) then
    return marker
  end
  for _, prompt in ipairs({ ' >>>', ' >' }) do
    local id, after = line:match('^([%a][%w]*%-[%w]+)' .. prompt .. '()', start)
    if id and ends_marker(line, after) then
      return id .. prompt, id
    end
  end
  return nil
end

local function find_marker(line, candidates)
  local start = #line:match('^%s*') + 1
  local marker, agent = marker_at(line, start)
  if marker then
    return marker, start, agent
  end
  for _, leader in ipairs(candidates) do
    if line:sub(start, start + #leader - 1) == leader then
      local col = start + #leader + #line:sub(start + #leader):match('^%s*')
      marker, agent = marker_at(line, col)
      if marker then
        return marker, col, agent
      end
    end
  end
  return nil
end

local function note_text(rest)
  local text = vim.trim(rest)
  text = text:gsub('%s*%-%->$', ''):gsub('%s*%*/$', '')
  return vim.trim(text)
end

local function parse_line(line, candidates)
  local marker, col, agent = find_marker(line, candidates)
  if not marker then
    return nil
  end
  local note = { col = col, kind = KINDS[marker] or 'agent', marker = marker, text = note_text(line:sub(col + #marker)) }
  note.agent = agent
  return note
end

function M.parse(lines, path, commentstring)
  local candidates = leaders(commentstring)
  local notes = {}
  for lnum, line in ipairs(lines) do
    local note = parse_line(line, candidates)
    if note then
      note.path, note.lnum = path, lnum
      table.insert(notes, note)
    end
  end
  return notes
end

local function buffer_path(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  return name ~= '' and vim.fs.normalize(name) or name
end

function M.at(bufnr, lnum)
  local line = vim.api.nvim_buf_get_lines(bufnr, lnum - 1, lnum, false)[1]
  local note = line and parse_line(line, leaders(vim.bo[bufnr].commentstring))
  if note then
    note.path, note.lnum = buffer_path(bufnr), lnum
  end
  return note
end

function M.note_line(indent, commentstring)
  local left, right = split_commentstring(commentstring)
  if left ~= '' and not left:match('%s$') then
    left = left .. ' '
  end
  if right ~= '' and not right:match('^%s') then
    right = ' ' .. right
  end
  local head = indent .. left .. '>> '
  return head .. right, #head + 1
end

function M.open(bufnr, winid)
  local lnum = vim.api.nvim_win_get_cursor(winid)[1]
  local current = vim.api.nvim_buf_get_lines(bufnr, lnum - 1, lnum, false)[1] or ''
  local commentstring = PLAIN_FILETYPES[vim.bo[bufnr].filetype] and '' or vim.bo[bufnr].commentstring
  local line, col = M.note_line(current:match('^%s*'), commentstring)
  local below = lnum + 1
  vim.api.nvim_buf_set_lines(bufnr, lnum, lnum, false, { line })
  vim.api.nvim_win_set_cursor(winid, { below, col - 1 })
  vim.api.nvim_win_call(winid, function()
    vim.cmd(col > #line and 'startinsert!' or 'startinsert')
  end)
  return below
end

local function unique_dirs(dirs)
  local seen, list = {}, {}
  for _, dir in pairs(dirs) do
    dir = dir and vim.fs.normalize(dir)
    if dir and not seen[dir] and vim.fn.isdirectory(dir) == 1 then
      seen[dir] = true
      table.insert(list, dir)
    end
  end
  return list
end

local function search_with_rg(dirs, runner)
  local cmd = { 'rg', '--vimgrep', '--no-messages', '--color', 'never', '-e', SEARCH, '--' }
  local ok, result = pcall(runner.run, vim.list_extend(cmd, dirs))
  if not ok or result.code > 1 then
    return nil
  end
  local hits = {}
  for entry in result.stdout:gmatch('[^\n]+') do
    local path, lnum, text = entry:match('^(.-):(%d+):%d+:(.*)$')
    if path then
      table.insert(hits, { path = path, lnum = tonumber(lnum), text = text })
    end
  end
  return hits
end

local function readable_lines(path)
  local file = io.open(path, 'rb')
  if not file then
    return nil
  end
  local content = file:read('*a')
  file:close()
  if content:find('\0', 1, true) then
    return nil
  end
  return vim.split(content, '\r?\n')
end

local function search_with_fs(dirs)
  local hits = {}
  local function skip(name)
    return not vim.startswith(name, '.') and name ~= 'node_modules'
  end
  for _, dir in ipairs(dirs) do
    for name, kind in vim.fs.dir(dir, { depth = math.huge, skip = skip }) do
      local path = vim.fs.joinpath(dir, name)
      if kind == 'file' and not vim.fs.basename(name):match('^%.') then
        for lnum, text in ipairs(readable_lines(path) or {}) do
          if text:find('[<>][<>]') or text:find('%w >') then
            table.insert(hits, { path = path, lnum = lnum, text = text })
          end
        end
      end
    end
  end
  return hits
end

function M.collect(dirs, runner)
  local roots = unique_dirs(dirs)
  if #roots == 0 then
    return {}
  end
  local hits = search_with_rg(roots, runner) or search_with_fs(roots)
  local notes, seen = {}, {}
  local candidates = leaders('')
  for _, hit in ipairs(hits) do
    local path = vim.fs.normalize(hit.path)
    local key = path .. ':' .. hit.lnum
    local note = not seen[key] and parse_line(hit.text, candidates)
    if note then
      seen[key] = true
      note.path, note.lnum = path, hit.lnum
      table.insert(notes, note)
    end
  end
  table.sort(notes, function(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    return a.lnum < b.lnum
  end)
  return notes
end

-- The agent question a note answers: itself, or the nearest one in the run of notes right above it.
function M.question_for(bufnr, note)
  if note.agent then
    return note
  end
  local candidates = leaders(vim.bo[bufnr].commentstring)
  local lnum = note.lnum - 1
  while lnum >= 1 do
    local above = parse_line(vim.api.nvim_buf_get_lines(bufnr, lnum - 1, lnum, false)[1], candidates)
    if not above then
      return nil
    end
    if above.agent then
      above.path, above.lnum = note.path, lnum
      return above
    end
    lnum = lnum - 1
  end
  return nil
end

function M.to_quickfix(notes)
  return vim.tbl_map(function(note)
    return { filename = note.path, lnum = note.lnum, col = note.col, text = note.marker .. ' ' .. note.text }
  end, notes)
end

return M
