local M = {}

local DELAY_MS = 5000

local shown

function M.current()
  return shown
end

-- A green note in the command line that clears itself unless a newer one replaced it.
function M.ok(text, delay_ms)
  vim.api.nvim_set_hl(0, 'AgentWorkflowOk', { default = true, link = 'DiagnosticOk' })
  shown = text
  vim.api.nvim_echo({ { text, 'AgentWorkflowOk' } }, false, {})
  vim.defer_fn(function()
    if shown == text then
      shown = nil
      vim.api.nvim_echo({ { '' } }, false, {})
    end
  end, delay_ms or DELAY_MS)
end

return M
