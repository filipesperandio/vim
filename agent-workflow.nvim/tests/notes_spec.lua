local t = require('harness')
local notes = require('agent_workflow.notes')
local fake_runner = require('fake_runner')

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
  return path
end

local function scratch(lines, opts)
  vim.cmd('silent! %bwipeout!')
  local bufnr = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].commentstring = opts.commentstring or ''
  vim.o.eventignore = 'FileType'
  vim.bo[bufnr].filetype = opts.filetype or ''
  vim.o.eventignore = ''
  return bufnr
end

t.describe('notes.parse', function()
  t.it('reads plain notes in markdown', function()
    local parsed = notes.parse({ 'Intro', '>> Why three retries?', '  << Because the API flakes', '>>' }, '/p/tasks.md', '<!-- %s -->')
    t.eq(parsed, {
      { path = '/p/tasks.md', lnum = 2, col = 1, kind = 'mine', marker = '>>', text = 'Why three retries?' },
      { path = '/p/tasks.md', lnum = 3, col = 3, kind = 'agent', marker = '<<', text = 'Because the API flakes' },
      { path = '/p/tasks.md', lnum = 4, col = 1, kind = 'mine', marker = '>>', text = '' },
    })
  end)

  t.it('reads an agent question with its id and the loud >>> prompt', function()
    local parsed = notes.parse({ '# claude-12 >>> Keep three retries?', 'codex-4620f4 >>>', '>>> no id' }, '/a.rb', '# %s')
    t.eq(parsed, {
      { path = '/a.rb', lnum = 1, col = 3, kind = 'agent', agent = 'claude-12', marker = 'claude-12 >>>', text = 'Keep three retries?' },
      { path = '/a.rb', lnum = 2, col = 1, kind = 'agent', agent = 'codex-4620f4', marker = 'codex-4620f4 >>>', text = '' },
    })
  end)

  t.it('still reads the older single > prompt', function()
    local parsed = notes.parse({ '# claude-12 > Keep three retries?', 'codex-4620f4 >', 'a > b', 'x-1 >> y' }, '/a.rb', '# %s')
    t.eq(parsed, {
      { path = '/a.rb', lnum = 1, col = 3, kind = 'agent', agent = 'claude-12', marker = 'claude-12 >', text = 'Keep three retries?' },
      { path = '/a.rb', lnum = 2, col = 1, kind = 'agent', agent = 'codex-4620f4', marker = 'codex-4620f4 >', text = '' },
    })
  end)

  t.it('reads notes inside the buffer comment leader', function()
    local parsed = notes.parse({ '    # >> Rename this', 'x = 1' }, '/a.rb', '# %s')
    t.eq(#parsed, 1)
    t.eq(parsed[1].col, 7)
    t.eq(parsed[1].text, 'Rename this')
  end)

  t.it('reads notes behind fallback leaders and strips comment closers', function()
    local lines = { '// >> a', '-- << b', '<!-- >> c -->', '/* >> d */', ' * << e', '" >> f', '; >> g', '#>> h' }
    local texts = vim.tbl_map(function(note) return note.marker .. note.text end, notes.parse(lines, '/x', ''))
    t.eq(texts, { '>>a', '<<b', '>>c', '>>d', '<<e', '>>f', '>>g', '>>h' })
  end)

  t.it('uses a custom commentstring leader', function()
    t.eq(#notes.parse({ 'REM >> legacy' }, '/x.bat', 'REM %s'), 1)
  end)

  t.it('ignores redirects and heredocs', function()
    local lines = { 'cat <<EOF', '<<EOF', 'a >> b', 'echo hi >> log', '# >>not a note', 'x = a << 2' }
    t.eq(notes.parse(lines, '/x.sh', '# %s'), {})
  end)
end)

t.describe('notes.note_line', function()
  t.it('opens a note inside a line comment', function()
    t.eq({ notes.note_line('  ', '# %s') }, { '  # >> ', 8 })
    t.eq({ notes.note_line('', '//%s') }, { '// >> ', 7 })
  end)

  t.it('closes block comments after the cursor', function()
    t.eq({ notes.note_line('', '<!-- %s -->') }, { '<!-- >>  -->', 9 })
    t.eq({ notes.note_line('\t', '/*%s*/') }, { '\t/* >>  */', 8 })
  end)

  t.it('writes a bare marker without a commentstring', function()
    t.eq({ notes.note_line('', '') }, { '>> ', 4 })
  end)
end)

t.describe('notes.at', function()
  t.it('returns the note on the line with the buffer path', function()
    local bufnr = scratch({ 'x', '  -- >> check this' }, { commentstring = '-- %s' })
    vim.api.nvim_buf_set_name(bufnr, '/tmp/agent-workflow-notes/a.lua')
    t.eq(notes.at(bufnr, 2), {
      path = '/tmp/agent-workflow-notes/a.lua', lnum = 2, col = 6, kind = 'mine', marker = '>>', text = 'check this',
    })
    t.eq(notes.at(bufnr, 1), nil)
    t.eq(notes.at(bufnr, 9), nil)
  end)
end)

t.describe('notes.open', function()
  t.it('inserts a commented note below the cursor with its indent', function()
    local bufnr = scratch({ 'def a', '    call()', 'end' }, { commentstring = '# %s', filetype = 'ruby' })
    local winid = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(winid, { 2, 6 })
    t.eq(notes.open(bufnr, winid), 3)
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), { 'def a', '    call()', '    # >> ', 'end' })
    t.eq(vim.api.nvim_win_get_cursor(winid)[1], 3)
    vim.cmd('stopinsert')
  end)

  t.it('writes a bare note in markdown', function()
    local bufnr = scratch({ '- [ ] task' }, { commentstring = '<!-- %s -->', filetype = 'markdown' })
    notes.open(bufnr, vim.api.nvim_get_current_win())
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), { '- [ ] task', '>> ' })
    vim.cmd('stopinsert')
  end)

  t.it('places the cursor before a block comment closer', function()
    local bufnr = scratch({ 'body {}' }, { commentstring = '/* %s */', filetype = 'css' })
    local winid = vim.api.nvim_get_current_win()
    notes.open(bufnr, winid)
    t.eq(vim.api.nvim_buf_get_lines(bufnr, 1, 2, false), { '/* >>  */' })
    t.eq(vim.api.nvim_win_get_cursor(winid), { 2, 6 })
    vim.cmd('stopinsert')
  end)
end)

t.describe('notes.collect', function()
  local project, repo
  t.before_each(function()
    local base = t.tmpdir()
    project = base .. '/projects/p'
    repo = base .. '/repo'
    write(project .. '/changes/p/tasks.md', { '- [ ] task', '>> project note' })
    write(repo .. '/app/sender.rb', { 'def send', '  # << agent asks', '  a >> b', 'end', '  # claude-12 >>> which queue?' })
    write(repo .. '/lib/z.lua', { '-- >> lua note' })
  end)

  local expected = function()
    return {
      { path = project .. '/changes/p/tasks.md', lnum = 2, col = 1, kind = 'mine', marker = '>>', text = 'project note' },
      { path = repo .. '/app/sender.rb', lnum = 2, col = 5, kind = 'agent', marker = '<<', text = 'agent asks' },
      { path = repo .. '/app/sender.rb', lnum = 5, col = 5, kind = 'agent', agent = 'claude-12', marker = 'claude-12 >>>', text = 'which queue?' },
      { path = repo .. '/lib/z.lua', lnum = 1, col = 4, kind = 'mine', marker = '>>', text = 'lua note' },
    }
  end

  t.it('parses rg hits and drops false matches', function()
    local fake = fake_runner.new({
      { { 'rg' }, { stdout = table.concat({
        repo .. '/lib/z.lua:1:1:-- >> lua note',
        repo .. '/app/sender.rb:3:3:  a >> b',
        repo .. '/app/sender.rb:2:3:  # << agent asks',
        project .. '/changes/p/tasks.md:2:1:>> project note',
        repo .. '/app/sender.rb:2:3:  # << agent asks',
        repo .. '/app/sender.rb:5:3:  # claude-12 >>> which queue?',
      }, '\n') .. '\n' } },
    })
    t.eq(notes.collect({ project, repo }, fake), expected())
    local cmd = fake.calls[1].cmd
    t.eq(cmd[1], 'rg')
    t.truthy(vim.tbl_contains(cmd, '--vimgrep'))
    t.eq(vim.list_slice(cmd, #cmd - 1, #cmd), { project, repo })
  end)

  t.it('skips missing and duplicate dirs', function()
    local fake = fake_runner.new()
    notes.collect({ project, project, repo .. '/missing' }, fake)
    local cmd = fake.calls[1].cmd
    t.eq(cmd[#cmd], project)
    t.eq(cmd[#cmd - 1], '--')
  end)

  t.it('runs a real rg over the dirs', function()
    if vim.fn.executable('rg') ~= 1 then
      return
    end
    t.eq(notes.collect({ project, repo }, require('agent_workflow.runner').default), expected())
  end)

  t.it('respects .gitignore with rg', function()
    if vim.fn.executable('rg') ~= 1 then
      return
    end
    vim.fn.mkdir(repo .. '/.git', 'p')
    write(repo .. '/.gitignore', { 'vendor/' })
    write(repo .. '/vendor/x.rb', { '# >> ignored' })
    t.eq(#notes.collect({ repo }, require('agent_workflow.runner').default), 3)
  end)

  t.it('walks the dirs when rg cannot run', function()
    local missing = { run = function() error('ENOENT: no such file or directory (cmd): rg') end }
    write(repo .. '/.hidden/x.rb', { '# >> hidden' })
    t.eq(notes.collect({ project, repo }, missing), expected())
  end)

  t.it('returns nothing without dirs', function()
    t.eq(notes.collect({}, fake_runner.new()), {})
  end)
end)

t.describe('notes.to_quickfix', function()
  t.it('labels each item with its marker', function()
    local items = notes.to_quickfix({ { path = '/a', lnum = 2, col = 3, kind = 'agent', marker = '<<', text = 'why?' } })
    t.eq(items, { { filename = '/a', lnum = 2, col = 3, text = '<< why?' } })
  end)
end)
