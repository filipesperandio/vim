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
  'tpope/vim-sensible',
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
        'lua', 'vim', 'vimdoc', 'yaml', 'markdown', 'terraform', 'hcl', 'mermaid',
      })
      vim.api.nvim_create_autocmd('FileType', {
        pattern = {
          'ruby', 'typescript', 'typescriptreact', 'javascript', 'javascriptreact', 'json',
          'lua', 'vim', 'help', 'yaml', 'markdown', 'terraform', 'hcl', 'mermaid',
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
    enabled = false, -- off to keep nvim minimal; set true to bring it back
    dependencies = { 'saghen/blink.cmp' },
    lazy = false, -- keys below would otherwise defer loading (and LSP startup) until first press
    keys = {
      { 'gd', function() vim.lsp.buf.definition() end, desc = 'Go to definition' },
    },
    config = function()
      vim.lsp.config('*', { capabilities = require('blink.cmp').get_lsp_capabilities() })
      -- Projects without their own typescript fall back to the global install
      local tsc = vim.uv.fs_realpath(vim.fn.exepath('tsc'))
      if tsc then
        vim.lsp.config('ts_ls', { init_options = { tsserver = { fallbackPath = vim.fs.joinpath(vim.fs.dirname(vim.fs.dirname(tsc)), 'lib') } } })
      end
      vim.lsp.enable({ 'ruby_lsp', 'ts_ls' })
      vim.diagnostic.config({ virtual_text = true })
    end,
  },

  -- Completion fed by LSP/path/buffer. Keymaps (default preset):
  -- menu auto-shows, <C-n>/<C-p> select, <C-y> accept, <C-space> toggle docs.
  -- Tab is minuet's (below), falling back to Tab_Or_Complete.
  {
    'saghen/blink.cmp',
    enabled = false, -- off to keep nvim minimal; set true to bring it back
    version = '1.*', -- release version pulls the prebuilt fuzzy-matcher binary
    opts = {
      -- Off in markdown, where minuet's prose suggestions do the work
      enabled = function() return vim.bo.filetype ~= 'markdown' end,
      sources = { default = { 'lsp', 'path', 'buffer' } },
    },
  },

  -- AI ghost text from local Ollama models, no API cost: qwen2.5-coder:1.5b
  -- fills in code; qwen2.5:3b writes prose in markdown (switched per buffer).
  -- Tab accepts the whole suggestion, <A-a> one line, <A-w> one word,
  -- <A-]>/<A-[> cycle or trigger, <A-e> dismisses.
  {
    'milanglacier/minuet-ai.nvim',
    enabled = false, -- off to keep nvim minimal; set true to bring it back
    dependencies = { 'nvim-lua/plenary.nvim' },
    config = function()
      require('minuet').setup({
        provider = 'openai_fim_compatible',
        n_completions = 1,
        context_window = 1024,
        request_timeout = 5, -- the prose model can take ~3s on its first request
        virtualtext = {
          auto_trigger_ft = { '*' },
          keymap = {
            accept_line = '<A-a>',
            accept_word = '<A-w>',
            prev = '<A-[>',
            next = '<A-]>',
            dismiss = '<A-e>',
          },
        },
        provider_options = {
          openai_fim_compatible = {
            api_key = 'TERM', -- Ollama needs no key; minuet requires an env var name
            name = 'Ollama',
            end_point = 'http://localhost:11434/v1/completions',
            model = 'qwen2.5-coder:1.5b',
            optional = { max_tokens = 56, top_p = 0.9 },
          },
          openai_compatible = {
            api_key = 'TERM',
            name = 'Ollama',
            end_point = 'http://localhost:11434/v1/chat/completions',
            model = 'qwen2.5:3b',
            optional = { max_tokens = 120, top_p = 0.9 },
          },
        },
      })
      -- minuet has one global config, so point it at the buffer's model on entry
      local prose_filetypes = { markdown = true }
      vim.api.nvim_create_autocmd({ 'BufEnter', 'FileType' }, {
        callback = function()
          require('minuet').config.provider = prose_filetypes[vim.bo.filetype] and 'openai_compatible' or 'openai_fim_compatible'
        end,
      })
      -- After shared/functions.vim maps <Tab> to Tab_Or_Complete.
      vim.api.nvim_create_autocmd('VimEnter', {
        once = true,
        callback = function()
          vim.keymap.set('i', '<Tab>', function()
            local virtualtext = require('minuet.virtualtext')
            if virtualtext.action.is_visible() then
              virtualtext.action.accept()
            else
              local keys = vim.api.nvim_replace_termcodes(vim.fn.Tab_Or_Complete(), true, false, true)
              vim.api.nvim_feedkeys(keys, 'n', false)
            end
          end, { desc = 'Accept AI suggestion or complete' })
        end,
      })
    end,
  },

  -- Mermaid diagrams (.mmd): ,mp preview in the browser, ,mf format, ,mx stop
  {
    'kevalin/mermaid.nvim',
    dependencies = { 'nvim-treesitter/nvim-treesitter' },
    ft = 'mermaid',
    config = function()
      require('mermaid').setup({ lint = { enabled = vim.fn.executable('mmdc') == 1 } })
      local function map(lhs, cmd, desc)
        vim.keymap.set('n', lhs, '<cmd>' .. cmd .. '<CR>', { buffer = true, desc = desc })
      end
      vim.api.nvim_create_autocmd('FileType', {
        pattern = 'mermaid',
        callback = function()
          map('<leader>mp', 'MermaidPreview', 'Mermaid preview')
          map('<leader>mf', 'MermaidFormat', 'Mermaid format')
          map('<leader>mx', 'MermaidPreviewStop', 'Mermaid stop preview')
        end,
      })
    end,
  },

  -- Agent workflow: tasks, notes and agents driven from project files (,a keys)
  { dir = '~/.vim/agent-workflow.nvim', config = function() require('agent_workflow').setup({ statusline = true, vale = false, ultra_code = true }) end },
}
