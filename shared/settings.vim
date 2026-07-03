" vim: syntax=vim
" Editor options shared by vim and nvim. Sourced first, before plugins.

" Leader must be set before plugins load (lazy.nvim requirement)
let mapleader=","

" Sets options for vim instead of vi
set nocompatible

" Sets vi encoding to utf 8
set encoding=utf-8

set nowrap
set number

" Always show the status line
set laststatus=2

" Indentation
filetype plugin indent on
set tabstop=2
set shiftwidth=2
set expandtab
set smartindent
set autoindent

" Make splits open on the right
set splitright

" Highlights extra whitespaces at the end of the lines
highlight ExtraWhitespace ctermfg=10 ctermbg=4 guifg=#CF6A4C guibg=#420E09
match ExtraWhitespace /\s\+$\| \+\ze\t/

" Search: incremental, highlighted, wraps around,
" case-insensitive unless the pattern has uppercase
set incsearch
set hlsearch
set wrapscan
set ignorecase
set smartcase

" Shows the matching bracket
set showmatch

" Syntax highlighting
syntax on
set background=dark
set termguicolors

" Shows cmd that is currently being typed
set showcmd

" Show the current mode
set showmode

" set the forward slash to be the slash of note.  Backslashes suck
set shellslash

" Make command line two lines high
set ch=2

" Allow backspacing over indent, eol, and the start of an insert
set backspace=2

" Make sure that unsaved buffers that are to be put in the background are
" allowed to go in there (ie. the "must save first" error doesn't come up)
set hidden

" Make the 'cw' and like commands put a $ at the end instead of just deleting
" the text and replacing it
set cpoptions+=$

" Don't update the display while executing macros
set lazyredraw

" Hide the mouse pointer while typing
set mousehide

" Make the command-line completion better
set wildmenu
set wildignore+=*.swp,**/.git,**/node_modules,**/dist,**/build,**/tmp

" get rid of the silly characters in window separators
set fillchars=""

" Let the syntax highlighting for Java files allow cpp keywords
let java_allow_cpp_keywords = 1

set clipboard=unnamed
set nofoldenable

" Keep backups and swap files out of the working tree
set backup
set backupdir=~/.vim-tmp,~/.tmp,~/tmp,/var/tmp,/tmp
set directory=~/.vim-tmp,~/.tmp,~/tmp,/var/tmp,/tmp

" Thorfile, Rakefile, Vagrantfile and Gemfile are Ruby
au BufRead,BufNewFile {Gemfile,Rakefile,Vagrantfile,Thorfile,config.ru}    set ft=ruby

set autoread

" Reload buffers changed outside the editor (e.g. by Claude) when moving
" around: entering a window/buffer, regaining focus, or sitting idle
" (CursorHold fires after 'updatetime'). checktime is what makes
" 'autoread' actually look at the file.
augroup AutoReloadBuffers
  autocmd!
  autocmd FocusGained,BufEnter,WinEnter,CursorHold *
        \ if getcmdwintype() == '' | checktime | endif
augroup END

set path+=$PWD/src
