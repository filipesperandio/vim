local t = require('harness')

local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
local hook = root .. '/bin/agent-workflow-hook'

local function start_server()
  local address = t.tmpdir() .. '/nvim.sock'
  local setup = "vim.opt.rtp:prepend('" .. root .. "'); _G.received = {}; "
    .. 'vim.notify = function(message) table.insert(_G.received, message) end'
  local process = vim.system({ 'nvim', '--headless', '--clean', '--listen', address, '--cmd', 'lua ' .. setup })
  vim.wait(5000, function() return vim.uv.fs_stat(address) ~= nil end, 20)
  local channel = vim.fn.sockconnect('pipe', address, { rpc = true })
  return {
    address = address,
    received = function() return vim.rpcrequest(channel, 'nvim_exec_lua', 'return _G.received', {}) end,
    exec = function(code, args) return vim.rpcrequest(channel, 'nvim_exec_lua', code, args) end,
    stop = function()
      pcall(vim.rpcrequest, channel, 'nvim_command', 'qall!')
      process:wait(2000)
    end,
  }
end

local function run_hook(args, env, stdin)
  local cmd = vim.list_extend({ hook }, args)
  return vim.system(cmd, { env = vim.tbl_extend('force', { NVIM = '', AGENT_WORKFLOW_NVIM = '', TMUX_PANE = '', REX_BLOCK = '' }, env), stdin = stdin }):wait()
end

local function wait_for(server, count)
  local received = {}
  vim.wait(3000, function()
    received = server.received()
    return #received >= count
  end, 20)
  return received
end

t.describe('bin/agent-workflow-hook', function()
  t.it('forwards a Claude hook payload from stdin to $NVIM', function()
    local server = start_server()
    local payload = vim.json.encode({ hook_event_name = 'Notification', session_id = 's1', message = "Claude's waiting for your input" })
    local result = run_hook({ 'claude' }, { NVIM = server.address }, payload .. '\n')
    t.eq(result.code, 0)
    t.eq(wait_for(server, 1), { "claude: Claude's waiting for your input" })
    server.stop()
  end)

  t.it('prefers $AGENT_WORKFLOW_NVIM and reads the Codex payload from the last argument', function()
    local server = start_server()
    local payload = vim.json.encode({ type = 'agent-turn-complete', ['thread-id'] = 't1', ['last-assistant-message'] = 'All green' })
    local result = run_hook({ 'codex', payload }, { AGENT_WORKFLOW_NVIM = server.address, NVIM = '/nonexistent.sock' })
    t.eq(result.code, 0)
    t.eq(wait_for(server, 1), { 'codex: All green' })
    server.stop()
  end)

  t.it('passes the agent pane so SessionStart records the session on its task', function()
    local server = start_server()
    local path = vim.uv.fs_realpath(t.tmpdir()) .. '/tasks.md'
    vim.fn.writefile({ '- [ ] START Add retry', '  mode: factory · target: %7' }, path)
    server.exec("require('agent_workflow.notify').watch_tasks(...)", { path })
    local payload = vim.json.encode({ hook_event_name = 'SessionStart', session_id = "it's-1", cwd = '/r' })
    t.eq(run_hook({ 'claude' }, { NVIM = server.address, TMUX_PANE = '%7' }, payload).code, 0)
    vim.wait(3000, function() return vim.fn.readfile(path)[2]:find('session') ~= nil end, 20)
    t.eq(vim.fn.readfile(path), { '- [ ] START Add retry', "  mode: factory · target: %7 · session: it's-1" })
    server.stop()
  end)

  t.it('exits quietly without a Neovim to reach', function()
    local result = run_hook({ 'claude' }, {}, '{}')
    t.eq({ result.code, result.stdout, result.stderr }, { 0, '', '' })
  end)

  t.it('exits 0 when the server is gone', function()
    local result = run_hook({ 'claude' }, { NVIM = t.tmpdir() .. '/missing.sock' }, '{}')
    t.eq(result.code, 0)
  end)
end)
