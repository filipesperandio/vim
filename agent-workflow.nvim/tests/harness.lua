local M = {}

local results = { passed = 0, failed = 0 }

local function say(text)
  io.stdout:write(text, '\n')
end
local scopes = {}

local function full_name(name)
  local names = {}
  for _, scope in ipairs(scopes) do
    table.insert(names, scope.name)
  end
  table.insert(names, name)
  return table.concat(names, ' ')
end

local function run_before_each()
  for _, scope in ipairs(scopes) do
    for _, hook in ipairs(scope.before_each) do
      hook()
    end
  end
end

function M.describe(name, body)
  table.insert(scopes, { name = name, before_each = {} })
  body()
  table.remove(scopes)
end

function M.before_each(hook)
  table.insert(scopes[#scopes].before_each, hook)
end

function M.it(name, body)
  local ok, err = xpcall(function()
    run_before_each()
    body()
  end, debug.traceback)
  if ok then
    results.passed = results.passed + 1
    say('ok   ' .. full_name(name))
  else
    results.failed = results.failed + 1
    say('FAIL ' .. full_name(name) .. '\n' .. err)
  end
end

function M.eq(actual, expected, message)
  if not vim.deep_equal(actual, expected) then
    error(string.format('%sexpected %s, got %s', message and message .. ': ' or '', vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function M.truthy(value, message)
  if not value then
    error((message or 'expected a truthy value') .. ', got ' .. vim.inspect(value), 2)
  end
end

function M.falsy(value, message)
  if value then
    error((message or 'expected a falsy value') .. ', got ' .. vim.inspect(value), 2)
  end
end

function M.raises(fn, pattern)
  local ok, err = pcall(fn)
  if ok then
    error('expected an error', 2)
  end
  if pattern and not tostring(err):find(pattern) then
    error(string.format('expected error matching %q, got %q', pattern, tostring(err)), 2)
  end
  return err
end

function M.tmpdir()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, 'p')
  return dir
end

function M.run_file(path)
  local ok, err = xpcall(dofile, debug.traceback, path)
  if not ok then
    results.failed = results.failed + 1
    say('FAIL loading ' .. path .. '\n' .. err)
  end
  say(string.format('%s: %d passed, %d failed', vim.fn.fnamemodify(path, ':t'), results.passed, results.failed))
  return results.failed == 0
end

return M
