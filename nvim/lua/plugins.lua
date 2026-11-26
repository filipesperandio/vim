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
    branch = 'main', -- master's queries break on nvim 0.12; main needs the tree-sitter CLI
    lazy = false, -- main does not support lazy-loading
    build = ':TSUpdate',
    config = function()
      require('nvim-treesitter').install({
        'ruby', 'typescript', 'tsx', 'javascript', 'json',
        'lua', 'vim', 'vimdoc', 'yaml', 'markdown', 'terraform', 'hcl',
      })
      vim.api.nvim_create_autocmd('FileType', {
        pattern = {
          'ruby', 'typescript', 'typescriptreact', 'javascript', 'javascriptreact', 'json',
          'lua', 'vim', 'help', 'yaml', 'markdown', 'terraform', 'hcl',
        },
        callback = function()
          if pcall(vim.treesitter.start) then
            vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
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

  -- Agent workflow: tasks, notes and agents driven from project files (,a keys)
  { dir = '~/.vim/agent-workflow.nvim', config = function() require('agent_workflow').setup({ statusline = true }) end },
}
