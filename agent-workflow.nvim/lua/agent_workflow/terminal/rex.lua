local M = {}

local TERMINAL = 'com.superlogical.terminal'
local PRIORITY = { blocked = 4, error = 3, working = 2, idle = 1 }

function M.state_of(record_state)
  if PRIORITY[record_state] then
    return record_state
  end
  return 'idle'
end

function M.status_of(records)
  local status
  for _, record in ipairs(records or {}) do
    local state = M.state_of(record.state)
    if not status or PRIORITY[state] > PRIORITY[status] then
      status = state
    end
  end
  return status
end

local function basename(path)
  return path and vim.fs.basename(path)
end

function M.agent_of(block_id, process)
  local kind_of = require('agent_workflow.agent').kind_of
  local foreground = process and process.foreground
  if type(foreground) ~= 'table' then
    return nil
  end
  local candidates = { basename(foreground.argv0), foreground.name, basename(foreground.script) }
  for i = 1, 3 do
    local command = candidates[i]
    if kind_of(command) then
      return { terminal = 'rex', id = block_id, kind = kind_of(command), command = command }
    end
  end
end

function M.event_of(line)
  local ok, event = pcall(vim.json.decode, line, { luanil = { object = true, array = true } })
  if not ok or type(event) ~= 'table' or event.type ~= 'session_event' then
    return nil
  end
  local inner = (event.payload or {}).event or {}
  local block = inner.payload or {}
  if inner.type ~= 'block_event' or not block.block_id then
    return nil
  end
  local payload = block.payload or {}
  local state
  if block.name == 'program_status_changed' then
    state = M.state_of((payload.record or {}).state)
  elseif block.name == 'child_exited' and (payload.exit_code or 0) ~= 0 then
    state = 'error'
  else
    return nil
  end
  return { target = block.block_id, state = state, raw = event }
end

function M.new(runner, opts)
  opts = opts or {}
  local env = opts.env or vim.env
  local session, own_block = env.REX_SESSION, env.REX_BLOCK
  local adapter = { name = 'rex', supports = { status = true, events = true } }

  local function scoped(args)
    local cmd = { 'rex', args[1] }
    if session then
      vim.list_extend(cmd, { '-s', session })
    end
    return vim.list_extend(cmd, args, 2)
  end

  local function rex(args, run_opts)
    local result = runner.run(scoped(args), run_opts)
    if result.code ~= 0 then
      error('rex: ' .. vim.trim(result.stderr), 0)
    end
    return result.stdout
  end

  local function json(args)
    return vim.json.decode(rex(args), { luanil = { object = true, array = true } })
  end

  local function block_call(id, method)
    local result = runner.run(scoped({ 'block', 'call', '-b', id, method }))
    if result.code ~= 0 then
      return nil
    end
    local ok, decoded = pcall(vim.json.decode, result.stdout, { luanil = { object = true, array = true } })
    return ok and decoded or nil
  end

  local function tab_blocks()
    local blocks = json({ 'block', 'ls', '--json', '--short=false' }).blocks or {}
    local window
    for _, block in ipairs(blocks) do
      if block.block_id == own_block then
        window = block.window_id
      end
    end
    if not window then
      return {}
    end
    return vim.tbl_filter(function(block)
      return block.creator_name == TERMINAL and block.window_id == window
    end, blocks)
  end

  function adapter.list_agents()
    local agents = {}
    for _, block in ipairs(tab_blocks()) do
      local agent = M.agent_of(block.block_id, block_call(block.block_id, 'process'))
      if agent then
        table.insert(agents, agent)
      end
    end
    return agents
  end

  local function paste(target, text)
    local request = { block_id = target, event = { type = 'paste', payload = { text = text } } }
    if session then
      request.session_id = session
    end
    rex({ 'api', 'call', 'block.event', '-' }, { stdin = vim.json.encode(request) })
  end

  function adapter.send(target, text, send_opts)
    if text:find('\n') then
      paste(target, text)
    else
      rex({ 'send', '-b', target, '--', text })
    end
    if (send_opts or {}).submit ~= false then
      rex({ 'send-key', '-b', target, 'enter' })
    end
  end

  -- Opens a regular shell and types the command into it, so job control and history work as usual.
  function adapter.split(cwd, cmd, split_opts)
    local args = { 'split', '-c', cwd, '--json' }
    if own_block then
      vim.list_extend(args, { '-b', own_block })
    end
    local created = json(args)
    local id = (created.block_ids or {})[1]
    if not id then
      error('rex: split returned no block id', 0)
    end
    adapter.send(id, M.command_line(cmd, (split_opts or {}).env))
    local kind_of = require('agent_workflow.agent').kind_of
    return { terminal = 'rex', id = id, kind = kind_of(cmd[1]), command = cmd[1] }
  end

  function adapter.focus(target)
    rex({ 'focus', target })
  end

  function adapter.status(target)
    local result = block_call(target, 'program_status')
    return result and M.status_of(result.records) or nil
  end

  function adapter.events(on_event, on_exit)
    return runner.stream(scoped({ 'events', '--json' }), function(line)
      local event = M.event_of(line)
      if event then
        on_event(event)
      end
    end, on_exit)
  end

  return adapter
end

local function shell_quote(text)
  return "'" .. text:gsub("'", [['\'']]) .. "'"
end

function M.command_line(cmd, env_vars)
  local words = {}
  local keys = vim.tbl_keys(env_vars or {})
  table.sort(keys)
  for _, key in ipairs(keys) do
    table.insert(words, key .. '=' .. shell_quote(env_vars[key]))
  end
  for _, word in ipairs(cmd) do
    table.insert(words, shell_quote(word))
  end
  return table.concat(words, ' ')
end

return M
