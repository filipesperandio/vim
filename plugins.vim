" vim: syntax=vim
" vim-plug declarations for vim.
" Mirror of ~/.vim/nvim/lua/plugins.lua (nvim / lazy.nvim) — keep both in sync.
" Plugin settings and mappings live in ~/.vim/shared/plugin-config.vim.

" Bootstrap vim-plug if missing
if empty(glob('~/.vim/autoload/plug.vim'))
  silent execute '!curl -fLo ~/.vim/autoload/plug.vim --create-dirs
    \ https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim'
  autocmd VimEnter * PlugInstall --sync | source $MYVIMRC
endif

call plug#begin('~/.vim/plugged')

" Fuzzy finding
Plug 'junegunn/fzf', { 'do': { -> fzf#install() } }
Plug 'junegunn/fzf.vim'
Plug 'maxjacobson/vim-fzf-coauthorship'

" File tree and grep
Plug 'preservim/nerdtree'
Plug 'mileszs/ack.vim'

" git
Plug 'tpope/vim-fugitive'
Plug 'ruanyl/vim-gh-line'

" editing
Plug 'tpope/vim-abolish'
Plug 'tpope/vim-markdown'
Plug 'tpope/vim-surround'
Plug 'tpope/vim-commentary'
Plug 'docunext/closetag.vim'
Plug 'qpkorr/vim-bufkill'

" ruby / rails
Plug 'vim-ruby/vim-ruby'
Plug 'tpope/vim-rails'
Plug 'tpope/vim-rbenv'
Plug 'tpope/vim-bundler'
Plug 'KurtPreston/vim-autoformat-rails'
Plug 'slim-template/vim-slim'
Plug 'ngmy/vim-rubocop'

" javascript
Plug 'pangloss/vim-javascript'
Plug 'prettier/vim-prettier'

" markdown preview
Plug 'iamcco/markdown-preview.nvim', { 'do': { -> mkdp#util#install() } }

" terraform
Plug 'hashivim/vim-terraform'

" status bar
Plug 'vim-airline/vim-airline'

" color theme
Plug 'morhetz/gruvbox'

" copilot
Plug 'github/copilot.vim'

call plug#end()
