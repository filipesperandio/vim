local t = require('harness')
local highlight = require('agent_workflow.highlight')

local function marks(bufnr)
  local found = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(bufnr, highlight.namespace, 0, -1, { details = true })) do
    local details = mark[4]
    table.insert(found, {
      row = mark[2],
      col = mark[3],
      end_col = details.end_col,
      hl = details.hl_group,
      line_hl = details.line_hl_group,
      sign = details.sign_text and vim.trim(details.sign_text),
    })
  end
  table.sort(found, function(a, b) return a.row < b.row or (a.row == b.row and a.col < b.col) end)
  return found
end

local function buffer(lines, commentstring)
  vim.cmd('silent! %bwipeout!')
  local bufnr = vim.api.nvim_get_current_buf()
  vim.bo[bufnr].commentstring = commentstring or ''
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  return bufnr
end

t.describe('highlight.refresh', function()
  t.it('marks agent questions and my replies in their own colors', function()
    local bufnr = buffer({ 'intro', '# claude-12 >>> Keep retries?', '# >> mine', '<< legacy' }, '# %s')
    highlight.refresh(bufnr)
    t.eq(marks(bufnr), {
      { row = 1, col = 0, line_hl = 'AgentWorkflowQuestion', sign = '?' },
      { row = 1, col = 2, end_col = 15, hl = 'AgentWorkflowPrompt' },
      { row = 2, col = 0, line_hl = 'AgentWorkflowReply', sign = '>' },
      { row = 2, col = 2, end_col = 4, hl = 'AgentWorkflowReplyPrompt' },
      { row = 3, col = 0, line_hl = 'AgentWorkflowQuestion', sign = '?' },
      { row = 3, col = 0, end_col = 2, hl = 'AgentWorkflowPrompt' },
    })
  end)

  t.it('clears marks once the question is gone', function()
    local bufnr = buffer({ 'claude-1 > Why?' })
    highlight.refresh(bufnr)
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { 'answered' })
    highlight.refresh(bufnr)
    t.eq(marks(bufnr), {})
  end)

  t.it('follows edits once attached', function()
    local bufnr = buffer({ 'text' })
    highlight.attach()
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { 'codex-4620f4 >>> Which branch?' })
    vim.api.nvim_exec_autocmds('TextChanged', { buffer = bufnr })
    t.eq(#marks(bufnr), 2)
  end)
end)
