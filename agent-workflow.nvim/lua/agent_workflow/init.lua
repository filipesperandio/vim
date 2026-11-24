local M = {}

local defaults = {
  agent = 'claude',
  ultra_code = false,
  keymaps = true,
  notify = true,
}

local config = vim.deepcopy(defaults)

M.keys = {
  { 'p', 'project' },
  { 'a', 'pair' },
  { 'f', 'factory' },
  { 'F', 'factory_ask' },
  { 'n', 'note' },
  { 'r', 'resolve' },
  { 'R', 'resolve_file' },
  { 'q', 'notes' },
  { 't', 'tour' },
  { 'o', 'open' },
  { 'w', 'worktree' },
  { 's', 'status' },
  { 'P', 'pin' },
}

function M.setup(opts)
  config = vim.tbl_deep_extend('force', vim.deepcopy(defaults), opts or {})
  return config
end

function M.config()
  return config
end

return M
