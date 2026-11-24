local M = {}

local BUFFER = 'agent-workflow'

local function kind_of(command)
  return require('agent_workflow.agent').kind_of(command)
end

local function env_flags(env)
  local keys = vim.tbl_keys(env or {})
  table.sort(keys)
  local flags = {}
  for _, key in ipairs(keys) do
    vim.list_extend(flags, { '-e', key .. '=' .. env[key] })
  end
  return flags
end

function M.parse_panes(output)
  local agents = {}
  for line in vim.gsplit(output, '\n', { trimempty = true }) do
    local id, command = line:match('^(%%%d+) %d+ (.+)$')
    local kind = id and kind_of(command)
    if kind then
      table.insert(agents, { terminal = 'tmux', id = id, kind = kind, command = command })
    end
  end
  return agents
end

function M.new(runner, opts)
  opts = opts or {}
  local adapter = { name = 'tmux', supports = { status = false, events = false } }

  local function tmux(args, run_opts)
    local cmd = { 'tmux' }
    if opts.socket then
      vim.list_extend(cmd, { '-L', opts.socket })
    end
    local result = runner.run(vim.list_extend(cmd, args), run_opts)
    if result.code ~= 0 then
      error('tmux: ' .. vim.trim(result.stderr), 0)
    end
    return result.stdout
  end

  function adapter.list_agents()
    return M.parse_panes(tmux({ 'list-panes', '-F', '#{pane_id} #{pane_index} #{pane_current_command}' }))
  end

  function adapter.split(cwd, cmd, split_opts)
    local args = { 'split-window', '-h', '-P', '-F', '#{pane_id}', '-c', cwd }
    vim.list_extend(args, env_flags((split_opts or {}).env))
    table.insert(args, '--')
    local id = vim.trim(tmux(vim.list_extend(args, cmd)))
    return { terminal = 'tmux', id = id, kind = kind_of(cmd[1]), command = cmd[1] }
  end

  function adapter.send(target, text, send_opts)
    if text:find('\n') then
      tmux({ 'load-buffer', '-b', BUFFER, '-' }, { stdin = text })
      tmux({ 'paste-buffer', '-p', '-d', '-b', BUFFER, '-t', target })
    else
      tmux({ 'send-keys', '-t', target, '-l', '--', text })
    end
    if (send_opts or {}).submit ~= false then
      tmux({ 'send-keys', '-t', target, 'Enter' })
    end
  end

  function adapter.focus(target)
    tmux({ 'select-pane', '-t', target })
  end

  function adapter.status() return nil end

  function adapter.events() return nil end

  return adapter
end

return M
