local t = require('harness')
local fold = require('agent_workflow.fold')

local LINES = {
  '# Tasks',
  '',
  '- [ ] IN_PROGRESS Build',
  '  mode: factory · target: %1',
  '  Result: half done',
  '',
  '- [x] DONE Ship',
  '  Result: shipped',
  '  claude-12 >>> anything else?',
  '',
  '- [ ] Bare',
}

local function open_tasks(lines)
  vim.cmd('silent! %bwipeout!')
  local dir = vim.fs.normalize(vim.uv.fs_realpath(t.tmpdir()))
  local path = dir .. '/p/changes/p/tasks.md'
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return path
end

t.describe('fold.levels', function()
  t.it('makes each task with child lines one fold that starts at the task line', function()
    t.eq(fold.levels(LINES), { '0', '0', '>1', '1', '1', '0', '>1', '1', '1', '0', '0' })
  end)
end)

t.describe('fold.levels with spaced content', function()
  t.it('keeps an indented note block after an empty line inside the task fold', function()
    t.eq(fold.levels({
      '- [ ] PENDING Build',
      '  Result: waiting',
      '',
      '  >> keep three retries?',
      '  claude-12 >>> yes',
      '',
      '- [ ] Next',
    }), { '>1', '1', '1', '1', '1', '0', '0' })
  end)

  t.it('folds a tour from its heading to the next task or heading', function()
    t.eq(fold.levels({
      '- [ ] Build',
      '',
      '## Tour: Build',
      '',
      '1. [a.rb:3](a.rb#L3)',
      '   one',
      '',
      '## Notes',
    }), { '0', '0', '>1', '1', '1', '1', '0', '0' })
  end)
end)

t.describe('fold.levels with a tour inside a task', function()
  t.it('nests the tour fold inside the task fold', function()
    t.eq(fold.levels({
      '- [ ] Build',
      '  Result: x',
      '',
      '  ### PR #1 tour',
      '',
      '  1. [a](a.rb)',
      '     one',
      '',
      '- [ ] Next',
    }), { '>1', '1', '1', '>2', '2', '2', '2', '0', '0' })
  end)
end)

t.describe('fold.attach', function()
  t.it('folds tasks.md by task with DONE tasks closed', function()
    open_tasks(LINES)
    fold.attach(vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win())
    t.eq(vim.wo.foldmethod, 'expr')
    t.eq(vim.fn.foldclosed(3), -1)
    t.eq(vim.fn.foldclosed(8), 7)
    t.eq(vim.fn.foldclosedend(7), 9)
    t.eq(vim.fn.foldlevel(11), 0)
  end)

  t.it('keeps the tour of a DONE task closed when the task is opened', function()
    open_tasks({ '- [x] DONE Ship', '  Result: shipped', '', '  ### PR #1 tour', '  1. [a](a.rb)', '     one' })
    fold.attach(vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win())
    t.eq(vim.fn.foldclosed(2), 1)
    vim.cmd('1foldopen')
    t.eq(vim.fn.foldclosed(2), -1)
    t.eq(vim.fn.foldclosed(5), 4)
  end)

  t.it('closes the tour of a DONE task', function()
    open_tasks({ '- [x] DONE Ship', '', '- [ ] Build', '', '## Tour: Ship', '', '1. [a](a.rb)', '', '## Tour: Build', '', '1. [b](b.rb)' })
    fold.attach(vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win())
    t.eq(vim.fn.foldclosed(7), 5)
    t.eq(vim.fn.foldclosed(11), -1)
  end)

  t.it('follows edits to the file', function()
    open_tasks(LINES)
    fold.attach(vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win())
    vim.api.nvim_buf_set_lines(0, 10, 11, false, { '- [ ] Bare', '  Result: now with a child' })
    t.eq(vim.fn.foldlevel(12), 1)
  end)
end)
