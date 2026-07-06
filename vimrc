" Entry point for vim.
" nvim uses ~/.vim/nvim/init.lua (via the ~/.config/nvim symlink) and
" sources the same shared/ files.

source $HOME/.vim/shared/settings.vim
" plugin-config before the manager: some plugins (e.g. ack.vim) read
" their g:* settings while loading
source $HOME/.vim/shared/plugin-config.vim
source $HOME/.vim/plugins.vim
source $HOME/.vim/shared/shortcuts.vim
source $HOME/.vim/shared/functions.vim
source $HOME/.vim/shared/tmux-ai.vim
source $HOME/.vim/shared/tmux-test.vim

" matchit ships with vim as an optional package (nvim enables it by default)
packadd! matchit

silent! colorscheme gruvbox
