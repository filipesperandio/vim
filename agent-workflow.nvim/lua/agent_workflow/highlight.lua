local notes = require('agent_workflow.notes')

local M = {}

M.namespace = vim.api.nvim_create_namespace('agent_workflow_questions')

local STYLES = {
  agent = { line = 'AgentWorkflowQuestion', prompt = 'AgentWorkflowPrompt', sign = '?', sign_hl = 'AgentWorkflowSign' },
  mine = { line = 'AgentWorkflowReply', prompt = 'AgentWorkflowReplyPrompt', sign = '>', sign_hl = 'AgentWorkflowReplySign' },
}

local function define_groups()
  vim.api.nvim_set_hl(0, 'AgentWorkflowQuestion', { default = true, bg = '#4a3a12', ctermbg = 58 })
  vim.api.nvim_set_hl(0, 'AgentWorkflowPrompt', { default = true, fg = '#1d2021', bg = '#fabd2f', bold = true, ctermfg = 234, ctermbg = 214, cterm = { bold = true } })
  vim.api.nvim_set_hl(0, 'AgentWorkflowSign', { default = true, fg = '#fabd2f', bold = true, ctermfg = 214, cterm = { bold = true } })
  vim.api.nvim_set_hl(0, 'AgentWorkflowReply', { default = true, bg = '#1e3a3c', ctermbg = 23 })
  vim.api.nvim_set_hl(0, 'AgentWorkflowReplyPrompt', { default = true, fg = '#1d2021', bg = '#8ec07c', bold = true, ctermfg = 234, ctermbg = 108, cterm = { bold = true } })
  vim.api.nvim_set_hl(0, 'AgentWorkflowReplySign', { default = true, fg = '#8ec07c', bold = true, ctermfg = 108, cterm = { bold = true } })
end

function M.refresh(bufnr)
  if not vim.api.nvim_buf_is_loaded(bufnr) or vim.bo[bufnr].buftype ~= '' then
    return
  end
  vim.api.nvim_buf_clear_namespace(bufnr, M.namespace, 0, -1)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  for _, note in ipairs(notes.parse(lines, '', vim.bo[bufnr].commentstring)) do
    local style = STYLES[note.kind]
    local row, col = note.lnum - 1, note.col - 1
    vim.api.nvim_buf_set_extmark(bufnr, M.namespace, row, 0, {
      line_hl_group = style.line,
      sign_text = style.sign,
      sign_hl_group = style.sign_hl,
    })
    vim.api.nvim_buf_set_extmark(bufnr, M.namespace, row, col, {
      end_col = col + #note.marker,
      hl_group = style.prompt,
      priority = 200,
    })
  end
end

function M.attach()
  define_groups()
  local group = vim.api.nvim_create_augroup('agent_workflow_highlight', { clear = true })
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = define_groups })
  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWinEnter', 'TextChanged', 'TextChangedI' }, {
    group = group,
    callback = function(args) M.refresh(args.buf) end,
  })
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    M.refresh(bufnr)
  end
end

return M
