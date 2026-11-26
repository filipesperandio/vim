local M = {}

M.namespace = vim.api.nvim_create_namespace('agent_workflow.vale')

local SEVERITY = {
  error = vim.diagnostic.severity.ERROR,
  warning = vim.diagnostic.severity.WARN,
  suggestion = vim.diagnostic.severity.HINT,
}

local plugin_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(
  vim.fs.normalize(vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p')))))

function M.config_path()
  return vim.fs.joinpath(plugin_root, 'vale', '.vale.ini')
end

function M.available()
  return vim.fn.executable('vale') == 1
end

function M.to_diagnostics(output)
  local ok, files = pcall(vim.json.decode, output or '')
  local diagnostics = {}
  if not ok or type(files) ~= 'table' then
    return diagnostics
  end
  for _, alerts in pairs(files) do
    if vim.islist(alerts) then
      for _, alert in ipairs(alerts) do
        table.insert(diagnostics, {
          lnum = alert.Line - 1,
          col = alert.Span[1] - 1,
          end_col = alert.Span[2],
          severity = SEVERITY[alert.Severity] or vim.diagnostic.severity.INFO,
          message = alert.Message,
          code = alert.Check,
          source = 'vale',
        })
      end
    end
  end
  return diagnostics
end

local function synced()
  return vim.uv.fs_stat(vim.fs.joinpath(plugin_root, 'vale', 'styles', 'Google')) ~= nil
end

local function in_project(path)
  return path ~= '' and vim.endswith(path, '.md') and require('agent_workflow.project').find(path) ~= nil
end

function M.lint(bufnr, opts)
  opts = opts or {}
  bufnr = bufnr == 0 and vim.api.nvim_get_current_buf() or bufnr
  local path = vim.api.nvim_buf_get_name(bufnr)
  local available = opts.executable or M.available
  if not available() or not in_project(path) then
    return false
  end
  local runner = opts.runner or require('agent_workflow.runner').default
  local function check()
    local cmd = { 'vale', '--config', M.config_path(), '--output=JSON', path }
    return runner.spawn(cmd, { cwd = vim.fs.dirname(path) }, function(result)
      if vim.api.nvim_buf_is_valid(bufnr) then
        vim.diagnostic.set(M.namespace, bufnr, M.to_diagnostics(result.stdout))
      end
    end)
  end
  if (opts.synced or synced)() then
    return check()
  end
  return runner.spawn({ 'vale', '--config', M.config_path(), 'sync' }, {}, check)
end

return M
