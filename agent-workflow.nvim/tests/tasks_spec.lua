local t = require('harness')
local tasks = require('agent_workflow.tasks')

local SAMPLE = {
  '# Tasks',
  '',
  '- [ ] Write the parser',
  '- [ ] IN_PROGRESS Add retry to webhook sender',
  '  mode: factory · session: 3f2a9c1e · worktree: ../core-webhook-retry · target: %12 · agent: claude',
  '  Result: Retries three times with backoff.',
  '* [x] DONE Ship it',
  '',
  '- [ ] PENDING Wait on me',
  '  What: explain the change',
  '  mode: pair',
}

t.describe('tasks.parse_line', function()
  t.it('reads the checkbox, status and title', function()
    t.eq(tasks.parse_line('  - [X] DONE Ship it'), { indent = '  ', checked = true, status = 'DONE', title = 'Ship it' })
  end)

  t.it('treats a missing status word as not started', function()
    t.eq(tasks.parse_line('- [ ] STARTING soon'), { indent = '', checked = false, status = nil, title = 'STARTING soon' })
  end)

  t.it('ignores lines that are not tasks', function()
    t.eq(tasks.parse_line('- plain item'), nil)
    t.eq(tasks.parse_line('-[ ] cramped'), nil)
  end)
end)

t.describe('tasks.parse', function()
  local parsed = tasks.parse(SAMPLE)

  t.it('numbers tasks in file order', function()
    t.eq(#parsed, 4)
    t.eq(vim.tbl_map(function(task) return task.index end, parsed), { 1, 2, 3, 4 })
  end)

  t.it('reads the meta and Result lines of a block', function()
    local task = parsed[2]
    t.eq(task.line, 4)
    t.eq(task.last_line, 6)
    t.eq(task.meta, { mode = 'factory', session = '3f2a9c1e', worktree = '../core-webhook-retry', target = '%12', agent = 'claude' })
    t.eq(task.meta_keys, { 'mode', 'session', 'worktree', 'target', 'agent' })
    t.eq(task.meta_line, 5)
    t.eq(task.result, 'Retries three times with backoff.')
    t.eq(task.result_line, 6)
  end)

  t.it('leaves meta empty when absent', function()
    t.eq(parsed[1].meta, {})
    t.eq(parsed[1].meta_line, nil)
    t.eq(parsed[1].result, nil)
  end)

  t.it('skips child lines without a known meta key', function()
    t.eq(parsed[4].meta_line, 11)
    t.eq(parsed[4].meta, { mode = 'pair' })
  end)

  t.it('ends a block at a blank or shallower line', function()
    t.eq(parsed[3].last_line, 7)
    t.eq(parsed[4].last_line, 11)
  end)

  t.it('keeps unknown meta keys', function()
    local task = tasks.parse({ '- [ ] x', '  mode: pair · reviewer: me' })[1]
    t.eq(task.meta_keys, { 'mode', 'reviewer' })
  end)

  t.it('reads a known key line without mode as meta', function()
    t.eq(tasks.parse({ '- [ ] x', '  worktree: ../wt · session: s1' })[1].meta, { worktree = '../wt', session = 's1' })
  end)

  t.it('does not read prose that names a meta key as meta', function()
    local task = tasks.parse({ '- [ ] Speed up', '  target: p95 under 200ms' })[1]
    t.eq(task.meta_line, nil)
    t.eq(task.last_line, 2)
  end)

  t.it('leaves a nested task its own meta and Result lines', function()
    local parsed = tasks.parse({ '- [ ] Parent', '  - [ ] Child', '    mode: factory · target: %5', '    Result: child result' })
    t.eq(parsed[1].meta, {})
    t.eq(parsed[1].result, nil)
    t.eq(parsed[1].last_line, 1)
    t.eq(parsed[2].meta, { mode = 'factory', target = '%5' })
    t.eq(parsed[2].result, 'child result')
  end)

  t.it('counts DONE as ticked', function()
    t.eq(tasks.parse({ '- [ ] DONE Ship' })[1].checked, true)
  end)
end)

t.describe('tasks.at and tasks.find', function()
  local parsed = tasks.parse(SAMPLE)

  t.it('finds the task whose block holds the line', function()
    t.eq(tasks.at(parsed, 5).index, 2)
    t.eq(tasks.at(parsed, 2), nil)
    t.eq(tasks.at(parsed, 8), nil)
  end)

  t.it('prefers the innermost nested task', function()
    local nested = tasks.parse({ '- [ ] parent', '  - [ ] child', '    mode: pair' })
    t.eq(tasks.at(nested, 3).title, 'child')
    t.eq(tasks.at(nested, 1).title, 'parent')
  end)

  t.it('matches every given field', function()
    t.eq(tasks.find(parsed, { session = '3f2a9c1e' }).index, 2)
    t.eq(tasks.find(parsed, { session = '3f2a9c1e', target = '%12' }).index, 2)
    t.eq(tasks.find(parsed, { session = '3f2a9c1e', target = '%13' }), nil)
    t.eq(tasks.find(parsed, { title = 'Ship it' }).index, 3)
  end)
end)

t.describe('tasks.render', function()
  t.it('writes the task, meta and Result lines', function()
    local task = tasks.parse(SAMPLE)[2]
    t.eq(tasks.render(task), vim.list_slice(SAMPLE, 4, 6))
  end)
end)

t.describe('tasks.update', function()
  local function update(lines, n, changes)
    return tasks.update(lines, tasks.parse(lines)[n], changes)
  end

  t.it('sets the status and ticks the box only for DONE', function()
    local lines = update(SAMPLE, 1, { status = 'DONE' })
    t.eq(lines[3], '- [x] DONE Write the parser')
    lines = update(SAMPLE, 3, { status = 'PENDING' })
    t.eq(lines[7], '* [ ] PENDING Ship it')
  end)

  t.it('clears the status word', function()
    local lines = update(SAMPLE, 2, { status = false })
    t.eq(lines[4], '- [ ] Add retry to webhook sender')
  end)

  t.it('does not mutate its input', function()
    local copy = vim.deepcopy(SAMPLE)
    update(SAMPLE, 2, { status = 'DONE', meta = { mode = false }, result = false })
    t.eq(SAMPLE, copy)
  end)

  t.it('adds a meta line below the task line', function()
    local lines, task = update(SAMPLE, 1, { meta = { mode = 'pair', target = '%3' } })
    t.eq(lines[4], '  mode: pair · target: %3')
    t.eq(lines[5], '- [ ] IN_PROGRESS Add retry to webhook sender')
    t.eq(task.meta, { mode = 'pair', target = '%3' })
    t.eq(task.last_line, 4)
  end)

  t.it('merges meta keys, appends new ones and removes false ones', function()
    local lines = update(SAMPLE, 2, { meta = { session = 'abc', worktree = false, target = false, agent = false, extra = '1' } })
    t.eq(lines[5], '  mode: factory · session: abc · extra: 1')
  end)

  t.it('drops the meta line when it becomes empty', function()
    local lines, task = update(SAMPLE, 4, { meta = { mode = false } })
    t.eq(vim.list_slice(lines, 9, #lines), { '- [ ] PENDING Wait on me', '  What: explain the change' })
    t.eq(task.meta_line, nil)
  end)

  t.it('replaces, adds and removes the Result line', function()
    local lines = update(SAMPLE, 2, { result = 'Done twice.' })
    t.eq(lines[6], '  Result: Done twice.')
    lines = update(SAMPLE, 2, { result = false })
    t.eq(lines[6], '* [x] DONE Ship it')
    local added, task = update(SAMPLE, 4, { status = 'DONE', result = 'Shipped.' })
    t.eq(vim.list_slice(added, 9, #added), { '- [x] DONE Wait on me', '  What: explain the change', '  mode: pair', '  Result: Shipped.' })
    t.eq(task.result_line, 12)
  end)

  t.it('writes new meta keys in the canonical order', function()
    local lines = update({ '- [ ] Build' }, 1, {
      status = 'START',
      meta = { target = '%12', agent = 'claude', zeta = '1', mode = 'factory', session = false },
    })
    t.eq(lines, { '- [ ] START Build', '  mode: factory · target: %12 · agent: claude · zeta: 1' })
  end)

  t.it('keeps a nested task out of its parent update', function()
    local lines = { '- [ ] Parent', '  - [ ] Child', '    mode: factory · target: %5' }
    t.eq(update(lines, 1, { meta = { mode = 'pair', target = '%9' } }), {
      '- [ ] Parent',
      '  mode: pair · target: %9',
      '  - [ ] Child',
      '    mode: factory · target: %5',
    })
  end)

  t.it('adds a meta line instead of overwriting prose', function()
    local lines = update({ '- [ ] Speed up', '  target: p95 under 200ms' }, 1, { meta = { mode = 'pair', target = '%9' } })
    t.eq(lines, { '- [ ] Speed up', '  mode: pair · target: %9', '  target: p95 under 200ms' })
  end)

  t.it('keeps a Scenarios line between the meta and Result lines', function()
    local lines = { '- [ ] Hold rewards', '  Scenarios: Reward above the limit · Reward at the limit' }
    local task = tasks.parse(lines)[1]
    t.eq(tasks.update(lines, task, { status = 'DONE', meta = { mode = 'factory' }, result = 'Held.' }), {
      '- [x] DONE Hold rewards',
      '  mode: factory',
      '  Scenarios: Reward above the limit · Reward at the limit',
      '  Result: Held.',
    })
  end)

  t.it('ticks an unticked DONE task on the next write', function()
    local lines = update({ '- [ ] DONE Ship' }, 1, { meta = { mode = 'pair' } })
    t.eq(lines, { '- [x] DONE Ship', '  mode: pair' })
  end)

  t.it('uses the indent of nested tasks', function()
    local lines = update({ '- [ ] parent', '    - [ ] child' }, 2, { meta = { mode = 'pair' }, result = 'ok' })
    t.eq(lines, { '- [ ] parent', '    - [ ] child', '      mode: pair', '      Result: ok' })
  end)

  t.it('returns the updated task with its index', function()
    local _, task = update(SAMPLE, 3, { status = 'IN_PROGRESS' })
    t.eq(task.index, 3)
    t.eq(task.status, 'IN_PROGRESS')
    t.eq(task.checked, false)
  end)
end)

t.describe('tasks files and buffers', function()
  local dir, path
  t.before_each(function()
    vim.cmd('silent! %bwipeout!')
    dir = t.tmpdir()
    path = dir .. '/tasks.md'
    vim.fn.writefile(SAMPLE, path)
  end)

  t.it('reads a file', function()
    t.eq(#tasks.read(path), 4)
  end)

  t.it('raises on a missing file', function()
    t.raises(function() tasks.read(dir .. '/missing.md') end, 'tasks: cannot read')
  end)

  t.it('reads a modified buffer instead of the file', function()
    vim.cmd('noautocmd edit ' .. path)
    vim.api.nvim_buf_set_lines(0, -1, -1, false, { '- [ ] Fifth' })
    t.eq(#tasks.read(path), 5)
  end)

  local function task_at(line)
    return tasks.at(tasks.read(path), line)
  end

  t.it('reads the disk even when the buffer is modified', function()
    vim.cmd('noautocmd edit ' .. path)
    vim.api.nvim_buf_set_lines(0, -1, -1, false, { '- [ ] Fifth' })
    t.eq(#tasks.read_disk(path), 4)
  end)

  t.it('updates the file when no buffer has it', function()
    local task = tasks.update_file(path, task_at(4), { status = 'PENDING' })
    t.eq(task.status, 'PENDING')
    t.eq(vim.fn.readfile(path)[4], '- [ ] PENDING Add retry to webhook sender')
  end)

  t.it('updates and saves a loaded buffer', function()
    vim.cmd('noautocmd edit ' .. path)
    local bufnr = vim.api.nvim_get_current_buf()
    tasks.update_file(path, task_at(3), { status = 'START', meta = { mode = 'factory' } })
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 2, 4, false), { '- [ ] START Write the parser', '  mode: factory' })
    t.falsy(vim.bo[bufnr].modified)
    t.eq(vim.fn.readfile(path)[4], '  mode: factory')
  end)

  t.it('rewrites only the block in a buffer', function()
    vim.cmd('noautocmd edit ' .. path)
    local bufnr = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, { '# Unsaved heading' })
    tasks.update_buffer(bufnr, 4, { result = false })
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 0, 1, false), { '# Unsaved heading' })
    t.eq(vim.api.nvim_buf_line_count(bufnr), #SAMPLE - 1)
  end)

  t.it('raises when the task is gone', function()
    t.raises(function() tasks.update_file(path, { line = 5, title = 'Missing' }, { status = 'DONE' }) end, 'tasks: no task "Missing"')
  end)

  t.it('keeps what the agent wrote on disk when the buffer is stale', function()
    vim.fn.writefile({ '- [ ] One', '- [ ] Two' }, path)
    vim.cmd('noautocmd edit ' .. path)
    local bufnr = vim.api.nvim_get_current_buf()
    local stale = tasks.parse(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))[1]
    vim.fn.writefile({ '- [ ] Zero', '- [ ] IN_PROGRESS One', '  mode: factory · target: %5 · worktree: /w', '- [ ] Two' }, path)
    tasks.update_file(path, stale, { meta = { session = 'abc' } })
    local expected = { '- [ ] Zero', '- [ ] IN_PROGRESS One', '  mode: factory · target: %5 · worktree: /w · session: abc', '- [ ] Two' }
    t.eq(vim.fn.readfile(path), expected)
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), expected)
    t.falsy(vim.bo[bufnr].modified)
  end)

  t.it('writes the disk and leaves unsaved buffer edits alone', function()
    vim.cmd('noautocmd edit ' .. path)
    local bufnr = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, { '# Unsaved heading' })
    tasks.update_file(path, tasks.read_disk(path)[1], { status = 'START' })
    t.eq(vim.fn.readfile(path)[1], '# Tasks')
    t.eq(vim.fn.readfile(path)[3], '- [ ] START Write the parser')
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 0, 1, false), { '# Unsaved heading' })
    t.truthy(vim.bo[bufnr].modified)
  end)
end)

t.describe('tasks with empty lines between them', function()
  local SPACED = {
    '- [ ] DONE First',
    '  mode: factory · pr: https://example.test/pr/1 · agent: claude',
    '  Result: Done.',
    '',
    '- [ ] Second',
  }

  t.it('keeps each task with its meta and result', function()
    local parsed = tasks.parse(SPACED)
    t.eq(#parsed, 2)
    t.eq(parsed[1].meta.pr, 'https://example.test/pr/1')
    t.eq(parsed[1].result, 'Done.')
    t.eq(parsed[1].last_line, 3)
  end)

  t.it('keeps the empty line when a task is updated', function()
    local parsed = tasks.parse(SPACED)
    local lines = tasks.update(SPACED, parsed[1], { meta = { branch = 'fw/first' } })
    t.eq(lines[1], '- [x] DONE pr: https://example.test/pr/1 First')
    t.eq(lines[2], '  mode: factory · agent: claude · branch: fw/first')
    t.eq(lines[4], '')
    t.eq(lines[5], '- [ ] Second')
  end)

  t.it('writes the session right after the agent', function()
    local line = '  mode: factory · agent: claude · branch: b'
    local task = tasks.parse({ '- [ ] Fourth', line })[1]
    t.eq(tasks.update({ '- [ ] Fourth', line }, task, { meta = { session = 's1' } })[2], '  mode: factory · agent: claude · session: s1 · branch: b')
  end)

  t.it('moves an existing session next to the agent', function()
    local line = '  mode: factory · session: s1 · target: %7 · agent: claude'
    local task = tasks.parse({ '- [ ] Fifth', line })[1]
    t.eq(tasks.update({ '- [ ] Fifth', line }, task, { meta = { branch = 'b' } })[2], '  mode: factory · target: %7 · agent: claude · session: s1 · branch: b')
  end)

  t.it('writes the pr on the task line, after the status', function()
    local task = tasks.parse({ '- [ ] DONE Third', '  mode: factory · target: %1' })[1]
    local lines = tasks.update({ '- [ ] DONE Third', '  mode: factory · target: %1' }, task, { meta = { pr = '#8623' } })
    t.eq(lines, { '- [x] DONE pr: #8623 Third', '  mode: factory · target: %1' })
  end)

  t.it('reads the pr from the task line, keeping it out of the title', function()
    local task = tasks.parse({ '- [x] DONE pr: #8627 Dashboard view', '  mode: factory' })[1]
    t.eq({ task.status, task.title, task.meta.pr }, { 'DONE', 'Dashboard view', '#8627' })
    t.eq(tasks.parse({ '- [ ] pr: #1 No status' })[1].title, 'No status')
  end)

  t.it('keeps the pr on the task line when the status changes', function()
    local task = tasks.parse({ '- [ ] PENDING pr: #5 Build' })[1]
    t.eq(tasks.update({ '- [ ] PENDING pr: #5 Build' }, task, { status = 'IN_PROGRESS' }), { '- [ ] IN_PROGRESS pr: #5 Build' })
  end)

  t.it('moves a pr from the meta line onto the task line', function()
    local lines = { '- [ ] Fourth', '  pr: #9 · mode: factory' }
    local task = tasks.parse(lines)[1]
    t.eq(task.meta.pr, '#9')
    t.eq(tasks.update(lines, task, { meta = { branch = 'b' } }), { '- [ ] pr: #9 Fourth', '  mode: factory · branch: b' })
  end)
end)
