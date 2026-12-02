local M = {}

M.namespace = vim.api.nvim_create_namespace('agent_workflow.merge')

local bases = {}

local function read(path)
  return vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}
end

function M.three_way(base, mine, theirs)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, 'p')
  local files = { mine = mine, base = base, theirs = theirs }
  for name, lines in pairs(files) do
    vim.fn.writefile(lines, vim.fs.joinpath(dir, name))
  end
  local result = vim.system({
    'git', 'merge-file', '-p', '-L', 'mine', '-L', 'base', '-L', 'agent',
    vim.fs.joinpath(dir, 'mine'), vim.fs.joinpath(dir, 'base'), vim.fs.joinpath(dir, 'theirs'),
  }, { text = true }):wait()
  vim.fn.delete(dir, 'rf')
  if result.code >= 128 then
    error('merge: ' .. vim.trim(result.stderr or ''), 0)
  end
  local merged = vim.split(result.stdout or '', '\n', { plain = true })
  if merged[#merged] == '' then
    table.remove(merged)
  end
  return merged, result.code
end

local function mark_conflicts(bufnr)
  local diagnostics = {}
  for index, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if vim.startswith(line, '<<<<<<< mine') then
      table.insert(diagnostics, {
        lnum = index - 1,
        col = 0,
        severity = vim.diagnostic.severity.ERROR,
        message = "Your edit and the agent's change touch the same lines; keep one side and delete the markers.",
        source = 'agent_workflow',
      })
    end
  end
  vim.diagnostic.set(M.namespace, bufnr, diagnostics)
  return #diagnostics
end

local function report(bufnr, conflicts)
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ':t')
  if conflicts > 0 then
    vim.notify(string.format("%s: %d conflict(s) with the agent's change; ]d to jump", name, conflicts), vim.log.levels.WARN)
  else
    vim.notify(string.format("%s: merged the agent's change into your edits", name), vim.log.levels.INFO)
  end
end

local function on_file_changed(bufnr)
  local reason = vim.v.fcs_reason
  if (reason ~= 'changed' and reason ~= 'conflict') or vim.fn.executable('git') ~= 1 then
    vim.v.fcs_choice = 'ask'
    return
  end
  vim.v.fcs_choice = 'reload'
  if not vim.bo[bufnr].modified then
    return
  end
  local theirs = read(vim.api.nvim_buf_get_name(bufnr))
  local mine = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local ok, merged, conflicts = pcall(M.three_way, bases[bufnr] or theirs, mine, theirs)
  if not ok then
    vim.v.fcs_choice = 'ask'
    vim.schedule(function() vim.notify(tostring(merged), vim.log.levels.ERROR) end)
    return
  end
  -- Reloading takes the agent's file and its timestamp; the merge then goes on top as unsaved edits.
  vim.schedule(function()
    if not vim.api.nvim_buf_is_valid(bufnr) then
      return
    end
    if not vim.deep_equal(merged, theirs) then
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, merged)
    end
    mark_conflicts(bufnr)
    report(bufnr, conflicts)
  end)
end

local function has_conflicts(bufnr)
  for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if vim.startswith(line, '<<<<<<< ') then
      return true
    end
  end
  return false
end

local function in_project(path)
  return require('agent_workflow.project').find(path) ~= nil
end

-- Brings in what the agent wrote since the last load or save, then writes. Never writes over
-- an agent edit: returns false and leaves the buffer unsaved when the two conflict.
function M.save(bufnr)
  if not vim.bo[bufnr].modified or vim.bo[bufnr].buftype ~= '' then
    return true
  end
  if has_conflicts(bufnr) then
    return false
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  local theirs = read(path)
  local base = bases[bufnr]
  if base and not vim.deep_equal(theirs, base) and vim.fn.executable('git') == 1 then
    local merged, conflicts = M.three_way(base, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), theirs)
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, merged)
    report(bufnr, mark_conflicts(bufnr))
    if conflicts > 0 then
      return false
    end
  end
  vim.api.nvim_buf_call(bufnr, function() vim.cmd('silent! write!') end)
  if vim.bo[bufnr].modified then
    return false
  end
  -- Set here too: a save from inside an autocommand does not fire BufWritePost.
  bases[bufnr] = read(path)
  return true
end

local function on_disk_change(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  if vim.api.nvim_get_mode().mode:match('^[iR]') then
    vim.api.nvim_create_autocmd('InsertLeave', {
      buffer = bufnr,
      once = true,
      callback = function() vim.cmd.checktime(bufnr) end,
    })
    return
  end
  if vim.fn.getcmdwintype() == '' then
    vim.cmd.checktime(bufnr)
  end
end

function M.track(bufnr)
  bufnr = bufnr == 0 and vim.api.nvim_get_current_buf() or bufnr
  local path = vim.api.nvim_buf_get_name(bufnr)
  if bases[bufnr] then
    return true
  end
  if path == '' or vim.bo[bufnr].buftype ~= '' or vim.fn.filereadable(path) ~= 1 then
    return false
  end
  bases[bufnr] = read(path)
  local watcher = require('agent_workflow.notify').watch(path, function() on_disk_change(bufnr) end)
  local group = vim.api.nvim_create_augroup('agent_workflow_merge_' .. bufnr, { clear = true })
  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWritePost' }, {
    group = group,
    buffer = bufnr,
    callback = function()
      bases[bufnr] = read(path)
      mark_conflicts(bufnr)
    end,
  })
  vim.api.nvim_create_autocmd('FileChangedShell', {
    group = group,
    buffer = bufnr,
    callback = function() on_file_changed(bufnr) end,
  })
  if in_project(path) then
    vim.api.nvim_create_autocmd('InsertLeave', {
      group = group,
      buffer = bufnr,
      nested = true,
      callback = function() M.save(bufnr) end,
    })
  end
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = group,
    buffer = bufnr,
    callback = function()
      watcher.stop()
      bases[bufnr] = nil
      pcall(vim.api.nvim_del_augroup_by_id, group)
    end,
  })
  return true
end

return M
