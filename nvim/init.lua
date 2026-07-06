-- Entry point for nvim (~/.config/nvim is a symlink to ~/.vim/nvim).
-- vim uses ~/.vim/vimrc and sources the same shared/ files.

-- Options first: lazy.nvim requires mapleader (set in settings.vim)
-- to be defined before setup()
vim.cmd('source ~/.vim/shared/settings.vim')

-- Bootstrap lazy.nvim if missing
local lazypath = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  vim.fn.system({
    'git', 'clone', '--filter=blob:none',
    'https://github.com/folke/lazy.nvim.git', '--branch=stable', lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

-- plugin-config before setup(): lazy sources plugin files during setup,
-- and some plugins (e.g. ack.vim) read their g:* settings while loading
vim.cmd('source ~/.vim/shared/plugin-config.vim')

require('lazy').setup('plugins')

vim.cmd('source ~/.vim/shared/shortcuts.vim')
vim.cmd('source ~/.vim/shared/functions.vim')
vim.cmd('source ~/.vim/shared/tmux-ai.vim')
vim.cmd('source ~/.vim/shared/tmux-test.vim')

vim.cmd('silent! colorscheme gruvbox')
