local t = require('harness')
local status = require('agent_workflow.status')
local tasks = require('agent_workflow.tasks')
local project = require('agent_workflow.project')

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
  return path
end

t.describe('status.counts', function()
  t.it('counts each status and the not started ones', function()
    local list = tasks.parse({
      '- [ ] START a', '- [ ] START b', '- [ ] PENDING c', '- [x] DONE d', '- [ ] e', '- [x] ticked by hand', '- [ ] IN_PROGRESS f',
    })
    t.eq(status.counts(list), { START = 2, IN_PROGRESS = 1, PENDING = 1, DONE = 2, NONE = 1 })
  end)
end)

t.describe('status.open_items', function()
  t.it('lists open tasks PENDING first, then by path and line', function()
    local items = status.open_items({
      ['/p/changes/b/tasks.md'] = tasks.parse({ '- [ ] START b1', '- [ ] PENDING b2', '- [ ] b3' }),
      ['/p/changes/a/tasks.md'] = tasks.parse({ '- [x] DONE a1', '- [ ] PENDING a2', '- [ ] IN_PROGRESS a3', '- [x] ticked' }),
    })
    t.eq(items, {
      { filename = '/p/changes/a/tasks.md', lnum = 2, col = 1, text = 'PENDING a2' },
      { filename = '/p/changes/b/tasks.md', lnum = 2, col = 1, text = 'PENDING b2' },
      { filename = '/p/changes/a/tasks.md', lnum = 3, col = 1, text = 'IN_PROGRESS a3' },
      { filename = '/p/changes/b/tasks.md', lnum = 1, col = 1, text = 'START b1' },
      { filename = '/p/changes/b/tasks.md', lnum = 3, col = 1, text = 'b3' },
    })
  end)

  t.it('returns nothing when every task is done', function()
    t.eq(status.open_items({ ['/x'] = tasks.parse({ '- [x] DONE a' }) }), {})
  end)
end)

t.describe('status.statusline', function()
  local root, found, tasks_path
  t.before_each(function()
    vim.cmd('silent! %bwipeout!')
    root = t.tmpdir() .. '/projects'
    vim.fn.mkdir(root, 'p')
    found = project.scaffold(root, 'p', {})
    tasks_path = write(found.dir .. '/changes/p/tasks.md', { '- [ ] PENDING a', '- [ ] PENDING b', '- [ ] IN_PROGRESS c', '- [ ] START d', '- [ ] START e', '- [ ] START f' })
    write(found.dir .. '/changes/other/tasks.md', { '- [x] DONE g' })
    vim.fn.mkdir(found.dir .. '/changes/empty', 'p')
  end)

  t.it('shows counts for the current buffer project', function()
    vim.cmd('noautocmd edit ' .. tasks_path)
    t.eq(status.statusline(), 'P2 I1 S3')
  end)

  t.it('omits zeros and caches until refresh', function()
    vim.cmd('noautocmd edit ' .. found.dir .. '/changes/p/proposal.md')
    t.eq(status.statusline(), 'P2 I1 S3')
    write(tasks_path, { '- [ ] PENDING a', '- [x] DONE b' })
    t.eq(status.statusline(), 'P2 I1 S3')
    status.refresh(found)
    t.eq(status.statusline(), 'P1')
  end)

  t.it('is empty when every task is done', function()
    write(tasks_path, { '- [x] DONE a' })
    status.refresh(found)
    vim.cmd('noautocmd edit ' .. tasks_path)
    t.eq(status.statusline(), '')
  end)

  t.it('is empty outside a project', function()
    vim.cmd('noautocmd edit ' .. t.tmpdir() .. '/plain.txt')
    t.eq(status.statusline(), '')
  end)

  t.it('picks up a project created after the first lookup', function()
    local later = root .. '/later/changes/later/proposal.md'
    vim.cmd('noautocmd edit ' .. later)
    t.eq(status.statusline(), '')
    local created = project.scaffold(root, 'later', {})
    write(created.dir .. '/changes/later/tasks.md', { '- [ ] START x' })
    status.refresh(created)
    t.eq(status.statusline(), 'S1')
  end)

  t.it('installs the counts before the ruler once', function()
    local saved = vim.go.statusline
    vim.go.statusline = '%f%=%l'
    status.install()
    status.install()
    t.eq(vim.go.statusline, "%f%=%{v:lua.require'agent_workflow'.statusline()} %l")
    vim.go.statusline = saved
  end)

  t.it('works as a statusline expression', function()
    vim.cmd('noautocmd edit ' .. tasks_path)
    local text = vim.api.nvim_eval_statusline("%{v:lua.require'agent_workflow.status'.statusline()}", {}).str
    t.eq(text, 'P2 I1 S3')
  end)
end)
