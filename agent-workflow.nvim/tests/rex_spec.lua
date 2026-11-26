local t = require('harness')
local fake_runner = require('fake_runner')
local rex = require('agent_workflow.terminal.rex')

local env = { REX_SESSION = 'session:s', REX_BLOCK = 'block:nvim' }

local function block(id, window, creator)
  return { block_id = id, window_id = window, creator_name = creator or 'com.superlogical.terminal' }
end

local function process(fields)
  return { stdout = vim.json.encode({ foreground = fields }) }
end

local function cmds(fake)
  return vim.tbl_map(function(call) return call.cmd end, fake.calls)
end

t.describe('rex adapter', function()
  t.it('lists agent blocks in the window of REX_BLOCK', function()
    local fake = fake_runner.new({
      { { 'rex', 'block', '-s', 'session:s', 'ls' }, {
        stdout = vim.json.encode({ blocks = {
          block('block:nvim', 'window:a'),
          block('block:claude', 'window:a'),
          block('block:other-tab', 'window:b'),
          block('block:viewer', 'window:a', 'com.superlogical.viewer'),
          block('block:codex', 'window:a'),
          block('block:shell', 'window:a'),
        } }),
      } },
      { { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:nvim' }, process({ name = 'nvim', argv0 = 'nvim' }) },
      { { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:claude' }, process({ name = '2.1.331', argv0 = 'claude' }) },
      { { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:codex' }, process({ name = 'node', script = '/usr/lib/bin/codex' }) },
      { { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:shell' }, { stdout = '{"foreground":null}' } },
    })
    t.eq(rex.new(fake, { env = env }).list_agents(), {
      { terminal = 'rex', id = 'block:claude', kind = 'claude', command = 'claude' },
      { terminal = 'rex', id = 'block:codex', kind = 'codex', command = 'codex' },
    })
    t.eq(fake.calls[1].cmd, { 'rex', 'block', '-s', 'session:s', 'ls', '--json', '--short=false' })
    t.eq(fake.calls[3].cmd, { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:claude', 'process' })
  end)

  t.it('lists no agents when REX_BLOCK is not in the session', function()
    local fake = fake_runner.new({
      { { 'rex', 'block', '-s', 'session:s', 'ls' }, { stdout = vim.json.encode({ blocks = { block('block:claude', 'window:b') } }) } },
      { { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:claude' }, process({ name = 'claude', argv0 = 'claude' }) },
    })
    t.eq(rex.new(fake, { env = env }).list_agents(), {})
    t.eq(rex.new(fake, { env = { REX_SESSION = 'session:s' } }).list_agents(), {})
  end)

  t.it('opens a shell beside REX_BLOCK and types the agent command into it', function()
    local fake = fake_runner.new({ { { 'rex', 'split' }, { stdout = '{"block_ids":["block:new"]}' } } })
    local agent = rex.new(fake, { env = env }).split('/repo', { 'codex', "it's done" }, { env = { AGENT_WORKFLOW_NVIM = '/sock' } })
    t.eq(agent, { terminal = 'rex', id = 'block:new', kind = 'codex', command = 'codex' })
    t.eq(cmds(fake), {
      { 'rex', 'split', '-s', 'session:s', '-c', '/repo', '--json', '-b', 'block:nvim' },
      { 'rex', 'send', '-s', 'session:s', '-b', 'block:new', '--', "AGENT_WORKFLOW_NVIM='/sock' 'codex' 'it'\\''s done'" },
      { 'rex', 'send-key', '-s', 'session:s', '-b', 'block:new', 'enter' },
    })
  end)

  t.it('types the bare command when no env is given', function()
    local fake = fake_runner.new({ { { 'rex', 'split' }, { stdout = '{"block_ids":["block:new"]}' } } })
    rex.new(fake, { env = {} }).split('/repo', { 'claude' })
    t.eq(fake.calls[1].cmd, { 'rex', 'split', '-c', '/repo', '--json' })
    t.eq(fake.calls[2].cmd, { 'rex', 'send', '-b', 'block:new', '--', "'claude'" })
  end)

  t.it('raises when split returns no block id', function()
    local fake = fake_runner.new({ { { 'rex', 'split' }, { stdout = '{"block_ids":[]}' } } })
    t.raises(function() rex.new(fake, { env = env }).split('/repo', { 'claude' }) end, 'no block id')
  end)

  t.it('sends a single line, then enter', function()
    local fake = fake_runner.new()
    rex.new(fake, { env = env }).send('block:c', 'work on task 2')
    t.eq(cmds(fake), {
      { 'rex', 'send', '-s', 'session:s', '-b', 'block:c', '--', 'work on task 2' },
      { 'rex', 'send-key', '-s', 'session:s', '-b', 'block:c', 'enter' },
    })
  end)

  t.it('pastes multi-line text as a paste event', function()
    local fake = fake_runner.new()
    rex.new(fake, { env = env }).send('block:c', 'one\ntwo', { submit = false })
    t.eq(cmds(fake), { { 'rex', 'api', '-s', 'session:s', 'call', 'block.event', '-' } })
    t.eq(vim.json.decode(fake.calls[1].opts.stdin), {
      session_id = 'session:s', block_id = 'block:c', event = { type = 'paste', payload = { text = 'one\ntwo' } },
    })
  end)

  t.it('focuses a block', function()
    local fake = fake_runner.new()
    rex.new(fake, { env = env }).focus('block:c')
    t.eq(fake.calls[1].cmd, { 'rex', 'focus', '-s', 'session:s', 'block:c' })
  end)

  t.it('raises rex errors with stderr', function()
    local fake = fake_runner.new({ { { 'rex', 'focus' }, { code = 1, stderr = 'Error: not found\n' } } })
    t.raises(function() rex.new(fake, { env = env }).focus('block:x') end, '^rex: Error: not found$')
  end)

  t.it('reads status from program_status, most urgent record first', function()
    local fake = fake_runner.new({
      { { 'rex', 'block', '-s', 'session:s', 'call', '-b', 'block:c', 'program_status' }, {
        stdout = vim.json.encode({ records = { { state = 'working' }, { id = 'x', state = 'blocked' }, { state = 'done' } } }),
      } },
    })
    t.eq(rex.new(fake, { env = env }).status('block:c'), 'blocked')
  end)

  t.it('maps done and unknown states to idle and empty records to nil', function()
    t.eq(rex.status_of({ { state = 'done' } }), 'idle')
    t.eq(rex.status_of({ { state = 'mystery' } }), 'idle')
    t.eq(rex.status_of({ { state = 'idle' }, { state = 'error' } }), 'error')
    t.eq(rex.status_of({}), nil)
  end)

  t.it('returns nil status when the call fails', function()
    local fake = fake_runner.new({ { { 'rex', 'block' }, { code = 1, stderr = 'gone' } } })
    t.eq(rex.new(fake, { env = env }).status('block:c'), nil)
  end)

  t.it('streams block events mapped onto states', function()
    local fake = fake_runner.new()
    local seen = {}
    local handle = rex.new(fake, { env = env }).events(function(event) table.insert(seen, event) end)
    local stream = fake.streams[1]
    t.eq(stream.cmd, { 'rex', 'events', '-s', 'session:s', '--json' })

    local function block_event(name, payload)
      return vim.json.encode({ type = 'session_event', payload = { session_id = 'session:s', event = {
        type = 'block_event',
        payload = { block_id = 'block:c', creator_name = 'com.superlogical.terminal', name = name, payload = payload },
      } } })
    end
    stream.on_line(block_event('program_status_changed', { id = '', record = { state = 'blocked', kind = 'permission' } }))
    stream.on_line(block_event('child_exited', { exit_code = 2, error = 'exit status 2' }))
    stream.on_line(block_event('child_exited', { exit_code = 0 }))
    stream.on_line(block_event('bell', {}))
    stream.on_line('{"type":"session_event","payload":{"event":{"type":"session_view_changed","payload":{}}}}')
    stream.on_line('not json')

    t.eq(vim.tbl_map(function(event) return { event.target, event.state } end, seen), {
      { 'block:c', 'blocked' },
      { 'block:c', 'error' },
    })
    t.eq(seen[1].raw.type, 'session_event')
    handle.stop()
    t.truthy(stream.stopped)
  end)

  t.it('passes the exit callback to the stream', function()
    local fake = fake_runner.new()
    local exited = false
    rex.new(fake, { env = env }).events(function() end, function() exited = true end)
    fake.streams[1].on_exit(1)
    t.truthy(exited)
  end)
end)
