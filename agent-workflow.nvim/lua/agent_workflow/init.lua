local M = {}

local defaults = {
  agent = 'claude',
  ultra_code = false,
  keymaps = true,
  notify = true,
  statusline = false,
  vale = true,
  merge = true,
  highlight = true,
  fold = true,
  links = true,
}

local config = vim.deepcopy(defaults)
local rex_stream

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
  { 'j', 'jump' },
  { 'w', 'worktree' },
  { 's', 'status' },
  { 'P', 'pin' },
  { 'l', 'lint' },
}

local TASKS_PATTERN = '*/changes/*/tasks.md'

function M.subcommands()
  return vim.tbl_map(function(key) return key[2] end, M.keys)
end

function M.run(subcommand, ...)
  local action = require('agent_workflow.actions')[subcommand]
  if not vim.tbl_contains(M.subcommands(), subcommand) or not action then
    vim.notify('agent_workflow: unknown subcommand ' .. tostring(subcommand), vim.log.levels.ERROR)
    return
  end
  local ok, err = pcall(action, ...)
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

function M.statusline()
  return require('agent_workflow.status').statusline()
end

local function map_keys()
  for _, key in ipairs(M.keys) do
    local suffix, subcommand = key[1], key[2]
    vim.keymap.set('n', '<leader>a' .. suffix, function() M.run(subcommand) end, { desc = 'Agent workflow: ' .. subcommand })
  end
  vim.keymap.set('x', '<leader>aa', function()
    local range = { from = vim.fn.line('v'), to = vim.fn.line('.') }
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<Esc>', true, false, true), 'nx', false)
    M.run('pair', range)
  end, { desc = 'Agent workflow: ask about the selection' })
end

local function watch(path)
  local ok, err = pcall(require('agent_workflow.notify').watch_tasks, path)
  if not ok then
    vim.notify(tostring(err), vim.log.levels.WARN)
  end
end

local function watch_open_buffers()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(bufnr)
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.fn.match(name, vim.fn.glob2regpat(TASKS_PATTERN)) >= 0 then
      watch(name)
    end
  end
end

local function follow_rex()
  local adapter = require('agent_workflow.terminal').detect()
  if rex_stream or not adapter or adapter.name ~= 'rex' or vim.fn.executable('rex') ~= 1 then
    return
  end
  local notify = require('agent_workflow.notify')
  local ok, stream = pcall(notify.follow_rex, adapter, notify.known_targets, function() rex_stream = nil end)
  if ok then
    rex_stream = stream
  else
    vim.notify(tostring(stream), vim.log.levels.WARN)
  end
end

local function start_notify()
  local group = vim.api.nvim_create_augroup('agent_workflow', { clear = true })
  vim.api.nvim_create_autocmd('BufReadPost', {
    group = group,
    pattern = TASKS_PATTERN,
    callback = function(args) watch(vim.api.nvim_buf_get_name(args.buf)) end,
  })
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = group,
    pattern = TASKS_PATTERN,
    callback = function(args)
      local path = vim.api.nvim_buf_get_name(args.buf)
      pcall(require('agent_workflow.notify').unwatch, path, { keep_factory = true })
    end,
  })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function() require('agent_workflow.notify').stop_all() end,
  })
  watch_open_buffers()
  follow_rex()
end

local function lint_on_save()
  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWritePost' }, {
    group = vim.api.nvim_create_augroup('agent_workflow_vale', { clear = true }),
    pattern = '*.md',
    callback = function(args) pcall(require('agent_workflow.vale').lint, args.buf) end,
  })
end

local function merge_agent_edits()
  local merge = require('agent_workflow.merge')
  vim.api.nvim_create_autocmd('BufReadPost', {
    group = vim.api.nvim_create_augroup('agent_workflow_merge', { clear = true }),
    callback = function(args) pcall(merge.track, args.buf) end,
  })
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then
      pcall(merge.track, bufnr)
    end
  end
end

local function fold_tasks()
  local fold = require('agent_workflow.fold')
  local group = vim.api.nvim_create_augroup('agent_workflow_fold', { clear = true })
  local function attach(bufnr)
    for _, winid in ipairs(vim.fn.win_findbuf(bufnr)) do
      local folded = vim.w[winid].agent_workflow_folded or {}
      if not folded[tostring(bufnr)] then
        folded[tostring(bufnr)] = true
        vim.w[winid].agent_workflow_folded = folded
        fold.attach(bufnr, winid)
      end
    end
  end
  vim.api.nvim_create_autocmd('BufWinEnter', {
    group = group,
    pattern = TASKS_PATTERN,
    callback = function(args) attach(args.buf) end,
  })
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = group,
    pattern = TASKS_PATTERN,
    callback = function(args) fold.detach(args.buf) end,
  })
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.fn.match(vim.api.nvim_buf_get_name(bufnr), vim.fn.glob2regpat(TASKS_PATTERN)) >= 0 then
      attach(bufnr)
    end
  end
end

local function follow_links()
  local function map(bufnr)
    local path = vim.api.nvim_buf_get_name(bufnr)
    if vim.bo[bufnr].filetype == 'markdown' and path ~= '' and require('agent_workflow.project').find(path) then
      vim.keymap.set('n', 'gf', function() require('agent_workflow.links').follow() end, {
        buffer = bufnr, desc = 'Agent workflow: follow the file link under the cursor',
      })
    end
  end
  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('agent_workflow_links', { clear = true }),
    pattern = 'markdown',
    callback = function(args) map(args.buf) end,
  })
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then
      map(bufnr)
    end
  end
end

function M.setup(opts)
  config = vim.tbl_deep_extend('force', vim.deepcopy(defaults), opts or {})
  if config.keymaps then
    map_keys()
  end
  if config.notify then
    start_notify()
  end
  if config.statusline then
    require('agent_workflow.status').install()
  end
  if config.vale then
    lint_on_save()
  end
  if config.merge then
    merge_agent_edits()
  end
  if config.highlight then
    require('agent_workflow.highlight').attach()
  end
  if config.fold then
    fold_tasks()
  end
  if config.links then
    follow_links()
  end
  return config
end

function M.config()
  return config
end

return M
