local M = {}

local function run(cmd, opts)
  opts = opts or {}
  local result = vim.system(cmd, { text = true, stdin = opts.stdin, cwd = opts.cwd, env = opts.env }):wait()
  return { code = result.code, stdout = result.stdout or '', stderr = result.stderr or '' }
end

local function stream(cmd, on_line, on_exit)
  local pending = ''
  local ok, process = pcall(vim.system, cmd, {
    text = true,
    stdout = function(_, data)
      if not data then
        return
      end
      pending = pending .. data
      for line in pending:gmatch('([^\n]*)\n') do
        vim.schedule(function() on_line(line) end)
      end
      pending = pending:match('[^\n]*$')
    end,
  }, function(result)
    if on_exit then
      vim.schedule(function() on_exit(result.code) end)
    end
  end)
  if not ok then
    return nil
  end
  return { stop = function() process:kill('sigterm') end }
end

local function spawn(cmd, opts, on_done)
  opts = opts or {}
  local ok = pcall(vim.system, cmd, { text = true, cwd = opts.cwd }, function(result)
    vim.schedule(function()
      on_done({ code = result.code, stdout = result.stdout or '', stderr = result.stderr or '' })
    end)
  end)
  return ok
end

M.default = { run = run, stream = stream, spawn = spawn }

return M
