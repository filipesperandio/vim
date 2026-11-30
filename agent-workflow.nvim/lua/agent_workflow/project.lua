local M = {}

local INDEX = '_index.md'

local function is_dir(path)
  return vim.fn.isdirectory(path) == 1
end

local function home_dir()
  return vim.fs.normalize(vim.env.HOME)
end

local function inside(path, dir)
  return path == dir or vim.startswith(path, dir .. '/')
end

function M.find_root(start_dir, home)
  local dir = vim.fs.normalize(start_dir)
  home = vim.fs.normalize(home)
  local stop = inside(dir, home) and home or '/'
  while true do
    local candidate = vim.fs.joinpath(dir, 'projects')
    if is_dir(candidate) then
      return candidate, true
    end
    if dir == stop or dir == '/' then
      break
    end
    dir = vim.fs.dirname(dir)
  end
  return vim.fs.joinpath(home, 'projects'), false
end

local function run(runner, cmd, opts)
  local result = runner.run(cmd, opts)
  if result.code ~= 0 then
    error('project: ' .. vim.trim(result.stderr), 0)
  end
  return result
end

local function git_output(runner, dir, args)
  local result = runner.run(vim.list_extend({ 'git', '-C', dir }, args))
  local output = vim.trim(result.stdout or '')
  if result.code ~= 0 or output == '' then
    return nil
  end
  return output
end

function M.create_root(path, runner)
  vim.fn.mkdir(path, 'p')
  if not M.repo_of(path, runner) then
    run(runner, { 'git', 'init', path })
  end
end

function M.repo_of(dir, runner)
  local top = git_output(runner, dir, { 'rev-parse', '--show-toplevel' })
  return top and vim.fs.normalize(top)
end

function M.branch_of(dir, runner)
  return git_output(runner, dir, { 'branch', '--show-current' })
end

local function project_at(dir)
  return {
    root = vim.fs.dirname(dir),
    dir = dir,
    name = vim.fs.basename(dir),
    index = M.read_index(dir),
  }
end

function M.find(path)
  local start = vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))
  if not is_dir(start) then
    start = vim.fs.dirname(start)
  end
  local dir = vim.fs.root(start, INDEX)
  return dir and project_at(vim.fs.normalize(dir)) or nil
end

local function expand_home(path)
  if path == '~' or vim.startswith(path, '~/') then
    return home_dir() .. path:sub(2)
  end
  return path
end

local function collapse_home(path)
  local home = home_dir()
  if inside(path, home) then
    return '~' .. path:sub(#home + 1)
  end
  return path
end

local function unquote(value)
  return (vim.trim(value):gsub('^(["\'])(.*)%1$', '%2'))
end

local function frontmatter(lines)
  if lines[1] ~= '---' then
    return {}
  end
  local body = {}
  for i = 2, #lines do
    if lines[i] == '---' then
      return body
    end
    table.insert(body, lines[i])
  end
  return {}
end

local function parse_frontmatter(lines)
  local repo, branches, list = nil, {}, nil
  for _, line in ipairs(frontmatter(lines)) do
    local key, value = line:match('^([%w_]+):%s*(.-)%s*$')
    local item = line:match('^%s+-%s+(.-)%s*$')
    if key then
      list = nil
      if key == 'repo' and value ~= '' then
        repo = unquote(value)
      elseif key == 'branches' then
        list = branches
        for name in (value:match('^%[(.*)%]$') or ''):gmatch('[^,%s]+') do
          table.insert(branches, unquote(name))
        end
      end
    elseif item and list then
      table.insert(list, unquote(item))
    end
  end
  return repo, branches
end

local function enclosing_repo(dir)
  local top = vim.fs.root(dir, '.git')
  return top and vim.fs.normalize(top) or nil
end

function M.read_index(dir)
  local path = vim.fs.joinpath(dir, INDEX)
  local lines = vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}
  local repo, branches = parse_frontmatter(lines)
  if repo then
    repo = vim.fs.normalize(expand_home(repo))
  else
    repo = enclosing_repo(dir)
  end
  return { repo = repo, branches = branches }
end

function M.render_index(index, name)
  local lines = { '---' }
  if index.repo then
    table.insert(lines, 'repo: ' .. collapse_home(vim.fs.normalize(index.repo)))
  end
  local branches = index.branches or {}
  if #branches == 0 then
    table.insert(lines, 'branches: []')
  else
    table.insert(lines, 'branches:')
    for _, branch in ipairs(branches) do
      table.insert(lines, '  - ' .. branch)
    end
  end
  vim.list_extend(lines, { '---', '# ' .. name })
  return lines
end

function M.scaffold(root, name, opts)
  opts = opts or {}
  local dir = vim.fs.joinpath(vim.fs.normalize(root), name)
  local index_path = vim.fs.joinpath(dir, INDEX)
  local index = { repo = opts.repo, branches = opts.branch and { opts.branch } or {} }
  local entry = index_path
  if not is_dir(dir) then
    local change = vim.fs.joinpath(dir, 'changes', name)
    vim.fn.mkdir(change, 'p')
    entry = vim.fs.joinpath(change, 'proposal.md')
    vim.fn.writefile(require('agent_workflow.skill').template('proposal', { name = name }), entry)
  end
  if vim.fn.filereadable(index_path) == 0 then
    vim.fn.writefile(M.render_index(index, name), index_path)
  end
  return vim.tbl_extend('force', project_at(dir), { entry = entry })
end

function M.has_index(root, name)
  return vim.fn.filereadable(vim.fs.joinpath(vim.fs.normalize(root), name, INDEX)) == 1
end

local function newest_change(dir)
  local newest = 0
  for name, kind in vim.fs.dir(dir, { depth = 10 }) do
    if kind == 'file' then
      local stat = vim.uv.fs_stat(vim.fs.joinpath(dir, name))
      if stat and stat.mtime.sec > newest then
        newest = stat.mtime.sec
      end
    end
  end
  return newest
end

function M.recent(root, limit)
  root = vim.fs.normalize(root)
  local found = {}
  if not is_dir(root) then
    return found
  end
  for name, kind in vim.fs.dir(root) do
    if kind == 'directory' and M.has_index(root, name) then
      table.insert(found, { name = name, changed = newest_change(vim.fs.joinpath(root, name)) })
    end
  end
  table.sort(found, function(a, b)
    if a.changed ~= b.changed then
      return a.changed > b.changed
    end
    return a.name < b.name
  end)
  local names = {}
  for i = 1, math.min(limit, #found) do
    names[i] = found[i].name
  end
  return names
end

function M.changes(project)
  local base = vim.fs.joinpath(project.dir, 'changes')
  local changes = {}
  for name, kind in vim.fs.dir(base) do
    if kind == 'directory' then
      local dir = vim.fs.joinpath(base, name)
      table.insert(changes, { name = name, dir = dir, tasks_path = vim.fs.joinpath(dir, 'tasks.md') })
    end
  end
  table.sort(changes, function(a, b) return a.name < b.name end)
  return changes
end

return M
