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

  -- nvim-only from here down: no mirror in plugins.vim

  -- Syntax trees: better highlighting and indent (ruby is a modest upgrade,
  -- typescript/tsx had nothing before)
  {
    'nvim-treesitter/nvim-treesitter',
    branch = 'master', -- frozen but stable branch; main is a rewrite with a different API
    build = ':TSUpdate',
    config = function()
      require('nvim-treesitter.configs').setup({
        ensure_installed = {
          'ruby', 'typescript', 'tsx', 'javascript', 'json',
          'lua', 'vim', 'vimdoc', 'yaml', 'markdown', 'terraform', 'hcl',
        },
        highlight = { enable = true },
        indent = { enable = true },
      })
    end,
  },

  -- LSP: ruby-lsp (includes rubocop diagnostics) and typescript-language-server.
  -- nvim 0.11 built-ins: grn rename, grr references, gra code action,
  -- gri implementation, K hover, [d ]d diagnostics, <C-w>d diagnostic float
  {
    'neovim/nvim-lspconfig',
    dependencies = { 'saghen/blink.cmp' },
    lazy = false, -- keys below would otherwise defer loading (and LSP startup) until first press
    keys = {
      { 'gd', function() vim.lsp.buf.definition() end, desc = 'Go to definition' },
    },
    config = function()
      vim.lsp.config('*', { capabilities = require('blink.cmp').get_lsp_capabilities() })
      vim.lsp.enable({ 'ruby_lsp', 'ts_ls' })
      vim.diagnostic.config({ virtual_text = true })
    end,
  },

  -- Completion fed by LSP/path/buffer. Keymaps (default preset):
  -- menu auto-shows, <C-n>/<C-p> select, <C-y> accept, <C-space> toggle docs.
  -- Tab stays with copilot/Tab_Or_Complete as before.
  {
    'saghen/blink.cmp',
    version = '1.*', -- release version pulls the prebuilt fuzzy-matcher binary
    opts = {
      sources = { default = { 'lsp', 'path', 'buffer' } },
    },
  },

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
