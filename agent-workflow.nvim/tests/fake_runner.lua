local M = {}

local function matches(expected, cmd)
  for i, part in ipairs(expected) do
    if cmd[i] ~= part then
      return false
    end
  end
  return true
end

function M.new(responses)
  local fake = { calls = {}, streams = {} }

  function fake.run(cmd, opts)
    table.insert(fake.calls, { cmd = cmd, opts = opts or {} })
    for _, response in ipairs(responses or {}) do
      if matches(response[1], cmd) then
        return vim.tbl_extend('keep', response[2], { code = 0, stdout = '', stderr = '' })
      end
    end
    return { code = 0, stdout = '', stderr = '' }
  end

  function fake.spawn(cmd, opts, on_done)
    on_done(fake.run(cmd, opts))
    return true
  end

  function fake.stream(cmd, on_line, on_exit)
    local stream = { cmd = cmd, on_line = on_line, on_exit = on_exit, stopped = false }
    table.insert(fake.streams, stream)
    return { stop = function() stream.stopped = true end }
  end

  return fake
end

return M
