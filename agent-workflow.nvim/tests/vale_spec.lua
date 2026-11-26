local t = require('harness')
local fake_runner = require('fake_runner')
local vale = require('agent_workflow.vale')

local function tmpdir()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, 'p')
  return vim.uv.fs_realpath(dir)
end

local function project_file(lines)
  local dir = tmpdir()
  vim.fn.writefile({ '---', '---', '# p' }, dir .. '/_index.md')
  local path = dir .. '/notes.md'
  vim.fn.writefile(lines, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return path, vim.api.nvim_get_current_buf()
end

local alerts = vim.json.encode({
  ['notes.md'] = {
    { Line = 2, Span = { 5, 8 }, Severity = 'warning', Message = "Cut 'just'; say it plainly.", Check = 'AgentWorkflow.Filler' },
    { Line = 3, Span = { 1, 1 }, Severity = 'suggestion', Message = 'Sentence over 30 words; split it.', Check = 'AgentWorkflow.SentenceLength' },
    { Line = 1, Span = { 1, 3 }, Severity = 'error', Message = 'Chat talk.', Check = 'AgentWorkflow.ChatTalk' },
  },
})

t.describe('vale.to_diagnostics', function()
  t.it('maps alerts to zero-based diagnostics with severities', function()
    local diagnostics = vale.to_diagnostics(alerts)
    t.eq(#diagnostics, 3)
    t.eq({ diagnostics[1].lnum, diagnostics[1].col, diagnostics[1].end_col }, { 1, 4, 8 })
    t.eq(diagnostics[1].severity, vim.diagnostic.severity.WARN)
    t.eq(diagnostics[1].code, 'AgentWorkflow.Filler')
    t.eq(diagnostics[1].source, 'vale')
    t.eq(diagnostics[2].severity, vim.diagnostic.severity.HINT)
    t.eq(diagnostics[3].severity, vim.diagnostic.severity.ERROR)
  end)

  t.it('reads empty or broken output as no diagnostics', function()
    t.eq(vale.to_diagnostics(''), {})
    t.eq(vale.to_diagnostics('not json'), {})
    t.eq(vale.to_diagnostics('{"Code":"E100","Text":"boom"}'), {})
  end)
end)

t.describe('vale.lint', function()
  t.it('runs vale with the bundled config and sets diagnostics on the buffer', function()
    local path, bufnr = project_file({ 'Great question.', 'We just do it.', 'Long.' })
    local runner = fake_runner.new({ { { 'vale' }, { code = 1, stdout = alerts } } })
    t.truthy(vale.lint(bufnr, { runner = runner, executable = function() return true end }))
    t.eq(runner.calls[1].cmd, { 'vale', '--config', vale.config_path(), '--output=JSON', path })
    t.eq(#vim.diagnostic.get(bufnr, { namespace = vale.namespace }), 3)
  end)

  t.it('downloads the style packages once before the first lint', function()
    local _, bufnr = project_file({ 'text' })
    local runner = fake_runner.new()
    vale.lint(bufnr, { runner = runner, executable = function() return true end, synced = function() return false end })
    t.eq(runner.calls[1].cmd, { 'vale', '--config', vale.config_path(), 'sync' })
    t.eq(runner.calls[2].cmd[4], '--output=JSON')
  end)

  t.it('does nothing when vale is not installed', function()
    local _, bufnr = project_file({ 'text' })
    local runner = fake_runner.new()
    t.falsy(vale.lint(bufnr, { runner = runner, executable = function() return false end }))
    t.eq(#runner.calls, 0)
  end)

  t.it('skips markdown outside a project', function()
    local path = tmpdir() .. '/README.md'
    vim.fn.writefile({ 'text' }, path)
    vim.cmd.edit(vim.fn.fnameescape(path))
    local runner = fake_runner.new()
    t.falsy(vale.lint(0, { runner = runner, executable = function() return true end }))
    t.eq(#runner.calls, 0)
  end)

  t.it('ships a config file', function()
    t.truthy(vim.uv.fs_stat(vale.config_path()), vale.config_path())
  end)
end)
