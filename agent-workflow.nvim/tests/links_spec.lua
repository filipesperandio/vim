local t = require('harness')
local links = require('agent_workflow.links')

local function real_tmpdir()
  return vim.fs.normalize(vim.uv.fs_realpath(t.tmpdir()))
end

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
  return path
end

t.describe('links.at', function()
  local line = '1. [client.rb:25-45](../../repo/client.rb#L25-L45) Prediction, [b](<b c.rb#L3>)'

  t.it('reads the link under the cursor, label or target', function()
    t.eq(links.at(line, 5, '/p/changes/x'), { path = '/p/repo/client.rb', lnum = 25, end_lnum = 45 })
    t.eq(links.at(line, 40, '/p/changes/x'), { path = '/p/repo/client.rb', lnum = 25, end_lnum = 45 })
    t.eq(links.at(line, 70, '/p/changes/x'), { path = '/p/changes/x/b c.rb', lnum = 3 })
  end)

  t.it('ignores text outside links and web links', function()
    t.eq(links.at(line, 58, '/p'), nil)
    t.eq(links.at('[site](https://example.com/a#L1)', 3, '/p'), nil)
  end)
end)

t.describe('links.follow', function()
  t.it('opens the linked file at its line', function()
    local dir = real_tmpdir()
    local code = write(dir .. '/repo/client.rb', { 'a', 'b', 'c', 'd' })
    local notes = write(dir .. '/projects/p/changes/p/tasks.md', { '1. [client.rb:3](../../../../repo/client.rb#L3-L4) step' })
    vim.cmd('silent! %bwipeout!')
    vim.cmd.edit(vim.fn.fnameescape(notes))
    vim.api.nvim_win_set_cursor(0, { 1, 6 })
    links.follow()
    t.eq(vim.api.nvim_buf_get_name(0), code)
    t.eq(vim.api.nvim_win_get_cursor(0)[1], 3)
  end)

  t.it('falls back to gf off a link', function()
    local dir = real_tmpdir()
    local other = write(dir .. '/other.md', { 'x' })
    local notes = write(dir .. '/notes.md', { 'see other.md' })
    vim.cmd('silent! %bwipeout!')
    vim.cmd.edit(vim.fn.fnameescape(notes))
    vim.api.nvim_win_set_cursor(0, { 1, 6 })
    links.follow()
    t.eq(vim.api.nvim_buf_get_name(0), other)
  end)
end)
