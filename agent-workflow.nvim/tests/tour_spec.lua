local t = require('harness')
local tour = require('agent_workflow.tour')

local BASE = '/work/projects/p/changes/c'

local LINES = {
  '- [ ] PENDING Add retry to webhook sender',
  '',
  '## Tour: Add retry to webhook sender',
  '',
  '1. [sender.rb:42](../../app/sender.rb#L42) Retry wraps the HTTP call',
  '2. [sender_spec.rb:10](../../spec/sender_spec.rb#L10-L18) Covers the backoff',
  '- [design](design.md) Why it is shaped this way',
  '* [range](/abs/x.rb#L3-7)',
  '- not a link, skipped',
  '',
  'Closing paragraph.',
  '- [after](after.md) not part of the tour',
  '',
  '### Tour: Add retry to webhook sender',
  '- [sender.rb](../../app/sender.rb#L50 "title") Second pass',
  '## Next section',
  '- [x](x.md) outside',
  '## Tour: Other task',
  '- [My File.md](My%20File.md#L2) spaced',
}

t.describe('tour.parse', function()
  local tours = tour.parse(LINES, BASE)

  t.it('finds every tour heading', function()
    t.eq(vim.tbl_map(function(item) return { item.title, item.line } end, tours), {
      { 'Add retry to webhook sender', 3 },
      { 'Add retry to webhook sender', 14 },
      { 'Other task', 18 },
    })
  end)

  t.it('resolves links against the base dir with line anchors', function()
    t.eq(tours[1].steps, {
      { path = '/work/projects/p/app/sender.rb', lnum = 42, label = 'sender.rb:42', text = 'Retry wraps the HTTP call' },
      { path = '/work/projects/p/spec/sender_spec.rb', lnum = 10, end_lnum = 18, label = 'sender_spec.rb:10', text = 'Covers the backoff' },
      { path = BASE .. '/design.md', lnum = 1, label = 'design', text = 'Why it is shaped this way' },
      { path = '/abs/x.rb', lnum = 3, end_lnum = 7, label = 'range', text = '' },
    })
  end)

  t.it('ends at a heading and drops link titles', function()
    t.eq(tours[2].steps, {
      { path = '/work/projects/p/app/sender.rb', lnum = 50, label = 'sender.rb', text = 'Second pass' },
    })
  end)

  t.it('decodes escaped paths', function()
    t.eq(tours[3].steps[1].path, BASE .. '/My File.md')
  end)

  t.it('reads an indented tour under the task, with wrapped notes', function()
    local parsed = tour.parse({
      '- [ ] PENDING Fix',
      '  ## Tour: Fix',
      '  1. [a](../../a.rb#L3) one',
      '     wraps here',
      '  2. [b](<../../my dir/b.rb#L9>) two',
      '- [ ] Next',
      '  3. [c](c.rb) outside',
    }, BASE)
    t.eq(#parsed, 1)
    t.eq(parsed[1].title, 'Fix')
    t.eq(parsed[1].steps, {
      { path = '/work/projects/p/a.rb', lnum = 3, label = 'a', text = 'one wraps here' },
      { path = '/work/projects/p/my dir/b.rb', lnum = 9, label = 'b', text = 'two' },
    })
  end)

  t.it('reads the note from the line under its link, with empty lines between steps', function()
    local parsed = tour.parse({
      '## Tour: Fix',
      '',
      '1. [a.rb:3](a.rb#L3)',
      '   Retry wraps the call',
      '',
      '2. [b.rb:9](b.rb#L9)',
      '   Covers the backoff',
    }, BASE)
    t.eq(vim.tbl_map(function(step) return step.text end, parsed[1].steps), { 'Retry wraps the call', 'Covers the backoff' })
  end)

  t.it('skips an intro paragraph before the first step', function()
    local parsed = tour.parse({
      '## Tour: Fix',
      '',
      'PR #8623, branch `fix`.',
      '',
      '1. [a.rb:3](a.rb#L3) one',
      '',
      'Closing words end the tour.',
      '2. [b.rb:9](b.rb#L9) outside',
    }, BASE)
    t.eq(vim.tbl_map(function(step) return step.text end, parsed[1].steps), { 'one' })
  end)

  t.it('returns nothing without tours', function()
    t.eq(tour.parse({ '# Tasks', '- [a](a.md)' }, BASE), {})
  end)
end)

t.describe('tour.for_task', function()
  local tours = tour.parse(LINES, BASE)

  t.it('picks the latest tour for the task title', function()
    t.eq(tour.for_task(tours, { title = 'Add retry to webhook sender' }).line, 14)
    t.eq(tour.for_task(tours, { title = 'Other task' }).line, 18)
  end)

  t.it('returns nil when the task has no tour', function()
    t.eq(tour.for_task(tours, { title = 'Missing' }), nil)
  end)
end)

t.describe('a tour inside its task', function()
  local tasks = require('agent_workflow.tasks')
  local INSIDE = {
    '- [x] DONE Add retry',
    '  pr: #8623 · mode: factory',
    '  Result: Retries three times.',
    '',
    '  ### PR #8623 tour',
    '',
    '  1. [a.rb:3](a.rb#L3)',
    '     Retry wraps the call',
    '',
    '- [ ] Log retries',
    '  ### PR #8624 tour',
    '  1. [b.rb:9](b.rb#L9)',
  }
  local tours = tour.parse(INSIDE, BASE)

  t.it('reads a heading that names the PR', function()
    t.eq(vim.tbl_map(function(item) return { item.heading, item.line } end, tours), { { 'PR #8623 tour', 5 }, { 'PR #8624 tour', 11 } })
    t.eq(tours[1].steps[1].text, 'Retry wraps the call')
  end)

  t.it('belongs to the task it sits in', function()
    local parsed = tasks.parse(INSIDE)
    t.eq(tour.for_task(tours, parsed[1], INSIDE).line, 5)
    t.eq(tour.for_task(tours, parsed[2], INSIDE).line, 11)
  end)
end)

t.describe('tour.to_quickfix', function()
  t.it('turns steps into items', function()
    local items = tour.to_quickfix(tour.parse(LINES, BASE)[1])
    t.eq(items[1], { filename = '/work/projects/p/app/sender.rb', lnum = 42, col = 1, text = 'Retry wraps the HTTP call' })
    t.eq(items[2], { filename = '/work/projects/p/spec/sender_spec.rb', lnum = 10, col = 1, end_lnum = 18, text = 'Covers the backoff' })
  end)

  t.it('loads into the quickfix list', function()
    vim.fn.setqflist({}, 'r', { items = tour.to_quickfix(tour.parse(LINES, BASE)[1]) })
    t.eq(#vim.fn.getqflist(), 4)
  end)
end)
