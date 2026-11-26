local t = require('harness')
local merge = require('agent_workflow.merge')

local function project_file(lines)
  local dir = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
  vim.fn.mkdir(dir, 'p')
  dir = vim.uv.fs_realpath(dir)
  vim.fn.writefile({ '---', '---', '# p' }, dir .. '/_index.md')
  local path = dir .. '/tasks.md'
  vim.fn.writefile(lines, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return path, vim.api.nvim_get_current_buf()
end

local function agent_writes(path, lines)
  vim.fn.writefile(lines, path)
  local later = os.time() + 5
  vim.uv.fs_utime(path, later, later)
end

local function lines(bufnr)
  return vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
end

local BASE = { 'one', 'two', 'three', 'four', 'five' }

t.describe('merge.three_way', function()
  t.it('merges edits on different lines', function()
    local merged, conflicts = merge.three_way(BASE, { 'ONE', 'two', 'three', 'four', 'five' }, { 'one', 'two', 'three', 'four', 'FIVE' })
    t.eq(merged, { 'ONE', 'two', 'three', 'four', 'FIVE' })
    t.eq(conflicts, 0)
  end)

  t.it('marks conflicts on the same line', function()
    local merged, conflicts = merge.three_way(BASE, { 'mine', 'two', 'three', 'four', 'five' }, { 'agent', 'two', 'three', 'four', 'five' })
    t.eq(conflicts, 1)
    t.eq(merged[1], '<<<<<<< mine')
    t.truthy(vim.tbl_contains(merged, '>>>>>>> agent'), 'agent marker')
  end)
end)

t.describe('merge.track', function()
  t.it('reloads a clean buffer with the agent version', function()
    local path, bufnr = project_file(BASE)
    merge.track(bufnr)
    agent_writes(path, { 'one', 'two', 'THREE', 'four', 'five' })
    vim.cmd.checktime()
    vim.wait(1000, function() return lines(bufnr)[3] == 'THREE' end)
    t.eq(lines(bufnr)[3], 'THREE')
    t.falsy(vim.bo[bufnr].modified, 'clean after reload')
  end)

  t.it('merges the agent change into unsaved edits and saves without a warning', function()
    local path, bufnr = project_file(BASE)
    merge.track(bufnr)
    vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, { 'ONE' })
    agent_writes(path, { 'one', 'two', 'three', 'four', 'FIVE' })
    vim.cmd.checktime()
    vim.wait(1000, function() return lines(bufnr)[1] == 'ONE' and lines(bufnr)[5] == 'FIVE' end)
    t.eq(lines(bufnr), { 'ONE', 'two', 'three', 'four', 'FIVE' })
    t.truthy(vim.bo[bufnr].modified, 'still unsaved')
    vim.cmd.write()
    t.eq(vim.fn.readfile(path), { 'ONE', 'two', 'three', 'four', 'FIVE' })
  end)

  t.it('leaves conflict markers and diagnostics when both edit the same line', function()
    local path, bufnr = project_file(BASE)
    merge.track(bufnr)
    vim.api.nvim_buf_set_lines(bufnr, 1, 2, false, { 'mine' })
    agent_writes(path, { 'one', 'agent', 'three', 'four', 'five' })
    vim.cmd.checktime()
    vim.wait(1000, function() return lines(bufnr)[2] == '<<<<<<< mine' end)
    t.eq(lines(bufnr)[2], '<<<<<<< mine')
    t.eq(#vim.diagnostic.get(bufnr, { namespace = merge.namespace }), 1)
  end)

  t.it('ignores files outside a project', function()
    local path = vim.fn.tempname() .. '.md'
    vim.fn.writefile({ 'x' }, path)
    vim.cmd.edit(vim.fn.fnameescape(path))
    t.falsy(merge.track(vim.api.nvim_get_current_buf()))
  end)
end)
