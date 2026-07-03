-- lazy.nvim plugin specs for nvim.
-- Mirror of ~/.vim/plugins.vim (vim / vim-plug) — keep both in sync.
-- Plugin settings and mappings live in ~/.vim/shared/plugin-config.vim.
return {
  -- Fuzzy finding
  { 'junegunn/fzf', build = function() vim.fn['fzf#install']() end },
  'junegunn/fzf.vim',
  'maxjacobson/vim-fzf-coauthorship',

  -- File tree and grep
  'preservim/nerdtree',
  'mileszs/ack.vim',

  -- git
  'tpope/vim-fugitive',
  'ruanyl/vim-gh-line',

  -- editing
  'tpope/vim-abolish',
  'tpope/vim-markdown',
  'tpope/vim-surround',
  'tpope/vim-commentary',
  'docunext/closetag.vim',
  'qpkorr/vim-bufkill',

  -- ruby / rails
  'vim-ruby/vim-ruby',
  'tpope/vim-rails',
  'tpope/vim-rbenv',
  'tpope/vim-bundler',
  'KurtPreston/vim-autoformat-rails',
  'slim-template/vim-slim',
  'ngmy/vim-rubocop',

  -- javascript
  'pangloss/vim-javascript',
  'prettier/vim-prettier',

  -- markdown preview
  { 'iamcco/markdown-preview.nvim', build = function() vim.fn['mkdp#util#install']() end },

  -- terraform
  'hashivim/vim-terraform',

  -- status bar
  'vim-airline/vim-airline',

  -- color theme
  'morhetz/gruvbox',

  -- copilot
  'github/copilot.vim',

  -- nvim-only: Claude Code integration (:ClaudeCode)
  {
    'coder/claudecode.nvim',
    config = true,
    lazy = false, -- keys below would otherwise defer loading until first press
    keys = {
      { '<leader>ac', '<cmd>ClaudeCode<cr>', desc = 'Toggle Claude' },
      { '<leader>af', '<cmd>ClaudeCodeFocus<cr>', desc = 'Focus Claude' },
      { '<leader>ar', '<cmd>ClaudeCode --resume<cr>', desc = 'Resume Claude' },
      { '<leader>aC', '<cmd>ClaudeCode --continue<cr>', desc = 'Continue Claude' },
      { '<leader>am', '<cmd>ClaudeCodeSelectModel<cr>', desc = 'Select Claude model' },
      { '<leader>ab', '<cmd>ClaudeCodeAdd %<cr>', desc = 'Add current buffer' },
      { '<leader>as', '<cmd>ClaudeCodeSend<cr>', mode = 'v', desc = 'Send to Claude' },
    },
  },
}
