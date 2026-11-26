local t = require('harness')
local notify = require('agent_workflow.notify')
local status = require('agent_workflow.status')

local real_watch = notify.watch
local real_refresh = status.refresh
local messages, refreshed, watchers

vim.notify = function(message, level)
  table.insert(messages, { message = message, level = level })
end

local function fake_watch(path, on_change)
  local watcher = { path = path, on_change = on_change, stopped = false }
  table.insert(watchers, watcher)
  return { stop = function() watcher.stopped = true end }
end

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
end

local function project_with_tasks(lines)
  local dir = vim.fs.normalize(vim.uv.fs_realpath(t.tmpdir()))
  write(dir .. '/_index.md', { '---', 'branches:', '  - main', '---', '# demo' })
  local path = dir .. '/changes/demo/tasks.md'
  write(path, lines)
  return dir, path
end

local function flush(condition)
  vim.wait(condition and 2000 or 300, condition or function() return false end, 10)
end

local function texts()
  return vim.tbl_map(function(m) return m.message end, messages)
end

t.describe('notify', function()
t.before_each(function()
  notify.stop_all()
  notify.watch = fake_watch
  status.refresh = function(project) table.insert(refreshed, project) end
  messages, refreshed, watchers = {}, {}, {}
end)

t.describe('notify.transitions', function()
  t.it('lists tasks whose status changed, matched by title', function()
    local old = { { title = 'a', status = 'START' }, { title = 'b', status = 'IN_PROGRESS' }, { title = 'c' } }
    local new = { { title = 'a', status = 'IN_PROGRESS' }, { title = 'b', status = 'IN_PROGRESS' }, { title = 'c', status = 'DONE' } }
    t.eq(notify.transitions(old, new), {
      { task = new[1], from = 'START', to = 'IN_PROGRESS' },
      { task = new[3], to = 'DONE' },
    })
  end)

  t.it('treats a new task with a status as a transition from nothing', function()
    local new = { { title = 'fresh', status = 'PENDING' }, { title = 'idle' } }
    t.eq(notify.transitions({}, new), { { task = new[1], to = 'PENDING' } })
  end)

  t.it('ignores tasks that were removed', function()
    t.eq(notify.transitions({ { title = 'gone', status = 'DONE' } }, {}), {})
  end)
end)

t.describe('notify.watch_tasks', function()
  t.it('watches each path once', function()
    local _, path = project_with_tasks({ '- [ ] START One' })
    notify.watch_tasks(path)
    notify.watch_tasks(path)
    t.eq(#watchers, 1)
    t.eq(watchers[1].path, path)
  end)

  t.it('notifies transitions to PENDING and DONE only', function()
    local _, path = project_with_tasks({ '- [ ] START One', '- [ ] START Two', '- [ ] Three' })
    notify.watch_tasks(path)
    write(path, { '- [ ] PENDING One', '- [x] DONE Two', '- [ ] IN_PROGRESS Three' })
    watchers[1].on_change(path)
    t.eq(texts(), { 'One: PENDING', 'Two: DONE' })
  end)

  t.it('does not repeat a transition on the next change', function()
    local _, path = project_with_tasks({ '- [ ] START One' })
    notify.watch_tasks(path)
    write(path, { '- [ ] PENDING One' })
    watchers[1].on_change(path)
    watchers[1].on_change(path)
    t.eq(texts(), { 'One: PENDING' })
  end)

  t.it('reloads the open buffer', function()
    local _, path = project_with_tasks({ '- [ ] START One' })
    vim.cmd('filetype plugin off')
    vim.cmd.edit(vim.fn.fnameescape(path))
    local bufnr = vim.api.nvim_get_current_buf()
    notify.watch_tasks(path)
    write(path, { '- [ ] PENDING One', '  Result: Needs a decision.' })
    watchers[1].on_change(path)
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), { '- [ ] PENDING One', '  Result: Needs a decision.' })
    vim.cmd('bwipeout!')
  end)

  t.it('notifies disk transitions while the buffer has unsaved edits', function()
    local _, path = project_with_tasks({ '- [ ] START One' })
    vim.cmd('noautocmd edit ' .. vim.fn.fnameescape(path))
    vim.api.nvim_buf_set_lines(0, -1, -1, false, { '- [ ] Unsaved' })
    notify.watch_tasks(path)
    write(path, { '- [ ] PENDING One' })
    watchers[1].on_change(path)
    t.eq(texts(), { 'One: PENDING' })
    vim.cmd('bwipeout!')
  end)

  t.it('stops watching a wiped tasks file unless a factory task is open', function()
    local _, idle = project_with_tasks({ '- [ ] START One' })
    local _, busy = project_with_tasks({ '- [ ] START Two', '  mode: factory · target: %3' })
    notify.watch_tasks(idle)
    notify.watch_tasks(busy)
    notify.unwatch(idle, { keep_factory = true })
    notify.unwatch(busy, { keep_factory = true })
    t.truthy(watchers[1].stopped)
    t.falsy(watchers[2].stopped)
  end)

  t.it('drops watchers of deleted files', function()
    local _, path = project_with_tasks({ '- [ ] START One', '  mode: factory · target: %3' })
    notify.watch_tasks(path)
    os.remove(path)
    t.eq(notify.known_targets(), {})
    t.truthy(watchers[1].stopped)
  end)

  t.it('refreshes the statusline counts for the project', function()
    local dir, path = project_with_tasks({ '- [ ] START One' })
    notify.watch_tasks(path)
    watchers[1].on_change(path)
    t.eq(#refreshed, 1)
    t.eq(refreshed[1].dir, dir)
  end)

  t.it('stops every watcher', function()
    local _, path = project_with_tasks({ '- [ ] START One' })
    notify.watch_tasks(path)
    notify.stop_all()
    t.truthy(watchers[1].stopped)
  end)
end)

t.describe('notify.watch', function()
  t.it('calls back once per burst of writes, also after a rename', function()
    notify.watch = real_watch
    local path = vim.uv.fs_realpath(t.tmpdir()) .. '/tasks.md'
    write(path, { 'one' })
    local calls = 0
    local watcher = notify.watch(path, function() calls = calls + 1 end)
    flush()
    calls = 0
    write(path, { 'two' })
    write(path, { 'three' })
    flush(function() return calls == 1 end)
    t.eq(calls, 1)

    write(path .. '.tmp', { 'renamed' })
    vim.uv.fs_rename(path .. '.tmp', path)
    flush(function() return calls == 2 end)
    t.eq(calls, 2)

    write(path, { 'after rename' })
    flush(function() return calls == 3 end)
    t.eq(calls, 3)

    write(vim.fs.dirname(path) .. '/decisions.md', { 'unrelated' })
    flush()
    t.eq(calls, 3, 'other files in the folder')
    watcher.stop()
  end)
end)

t.describe('notify.follow_rex', function()
  local function rex_adapter()
    local adapter = { supports = { events = true } }
    function adapter.events(on_event)
      adapter.emit = on_event
      return { stop = function() adapter.stopped = true end }
    end
    return adapter
  end

  t.it('notifies blocked and error states for known targets', function()
    local adapter = rex_adapter()
    notify.follow_rex(adapter, { b1 = 'Add retry', b2 = true })
    adapter.emit({ target = 'b1', state = 'blocked' })
    adapter.emit({ target = 'b2', state = 'error' })
    adapter.emit({ target = 'b1', state = 'working' })
    adapter.emit({ target = 'other', state = 'blocked' })
    t.eq(messages, {
      { message = 'Add retry: blocked', level = vim.log.levels.WARN },
      { message = 'b2: error', level = vim.log.levels.ERROR },
    })
  end)

  t.it('reads known targets from a function on each event', function()
    local adapter = rex_adapter()
    local known = {}
    notify.follow_rex(adapter, function() return known end)
    adapter.emit({ target = 'b1', state = 'blocked' })
    known.b1 = true
    adapter.emit({ target = 'b1', state = 'blocked' })
    t.eq(texts(), { 'b1: blocked' })
  end)

  t.it('returns nil without event support', function()
    t.eq(notify.follow_rex({ supports = { events = false } }, {}), nil)
  end)

  t.it('drops an exited stream and reports the exit', function()
    local adapter = rex_adapter()
    local exited = false
    function adapter.events(on_event, on_exit)
      adapter.emit, adapter.exit = on_event, on_exit
      return { stop = function() adapter.stopped = true end }
    end
    notify.follow_rex(adapter, {}, function() exited = true end)
    adapter.exit()
    t.truthy(exited)
    notify.stop_all()
    t.falsy(adapter.stopped, 'the exited stream is not stopped again')
  end)

  t.it('stops the event stream with stop_all', function()
    local adapter = rex_adapter()
    notify.follow_rex(adapter, {})
    notify.stop_all()
    t.truthy(adapter.stopped)
  end)
end)

t.describe('notify.on_hook', function()
  local function watched(lines)
    local _, path = project_with_tasks(lines)
    notify.watch_tasks(path)
    return path
  end

  t.it('names the task whose session sent a Claude notification', function()
    watched({ '- [ ] IN_PROGRESS Add retry', '  mode: factory · session: s-1 · target: %7' })
    local reply = notify.on_hook('claude', vim.json.encode({
      hook_event_name = 'Notification', session_id = 's-1', message = 'Claude needs your permission to use Bash', cwd = '/r',
    }))
    t.eq(reply, 'ok')
    flush(function() return #messages > 0 end)
    t.eq(texts(), { 'Add retry: Claude needs your permission to use Bash' })
  end)

  t.it('falls back to the source for an unknown session', function()
    notify.on_hook('claude', vim.json.encode({ hook_event_name = 'Notification', session_id = 'x', message = 'Claude is waiting for your input' }))
    flush(function() return #messages > 0 end)
    t.eq(texts(), { 'claude: Claude is waiting for your input' })
  end)

  t.it('remembers the pane of the last agent that notified', function()
    notify.on_hook('claude', vim.json.encode({ hook_event_name = 'Notification', session_id = 'x', message = 'waiting' }), '%4')
    flush(function() return #messages > 0 end)
    t.eq(notify.last_target(), '%4')
  end)

  t.it('reads Codex payloads and keeps the first line of the message', function()
    watched({ '- [ ] IN_PROGRESS Port parser', '  mode: factory · session: th-9 · agent: codex' })
    notify.on_hook('codex', vim.json.encode({ type = 'agent-turn-complete', ['thread-id'] = 'th-9', ['last-assistant-message'] = 'Done porting.\nDetails follow.' }))
    flush(function() return #messages > 0 end)
    t.eq(texts(), { 'Port parser: Done porting.' })
  end)

  t.it('records the session id on the open task running in the hook target', function()
    local path = watched({
      '- [x] DONE Old work',
      '  mode: pair · target: %7',
      '- [ ] START Add retry',
      '  mode: factory · target: %7 · agent: claude',
    })
    notify.on_hook('claude', vim.json.encode({ hook_event_name = 'SessionStart', session_id = 'new-session', cwd = '/r' }), '%7')
    flush(function() return vim.fn.readfile(path)[4]:find('new-session') ~= nil end)
    t.eq(vim.fn.readfile(path), {
      '- [x] DONE Old work',
      '  mode: pair · target: %7',
      '- [ ] START Add retry',
      '  mode: factory · target: %7 · agent: claude · session: new-session',
    })
    t.eq(messages, {}, 'SessionStart is silent')
  end)

  t.it('does not record sessions on pair tasks', function()
    local lines = {
      '- [ ] START One',
      '  mode: pair · target: %7',
      '- [ ] START Two',
      '  mode: pair · target: %7',
    }
    local path = watched(lines)
    notify.on_hook('claude', vim.json.encode({ hook_event_name = 'SessionStart', session_id = 's-2' }), '%7')
    flush()
    t.eq(vim.fn.readfile(path), lines)
  end)

  t.it('records sessions only on SessionStart', function()
    local lines = { '- [ ] START Add retry', '  mode: factory · target: %7 · session: s-1' }
    local path = watched(lines)
    notify.on_hook('claude', vim.json.encode({ hook_event_name = 'Stop', session_id = 's-other' }), '%7')
    flush(function() return #messages > 0 end)
    t.eq(vim.fn.readfile(path), lines)
  end)

  t.it('ignores payloads that are not JSON objects', function()
    t.eq(notify.on_hook('claude', 'not json'), 'ok')
    t.eq(notify.on_hook('codex', '"text"'), 'ok')
    flush()
    t.eq(messages, {})
  end)
end)

end)

notify.stop_all()
status.refresh = real_refresh
