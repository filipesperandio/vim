" vim: syntax=vim
" General mappings shared by vim and nvim.
" (mapleader is set in settings.vim — it must precede plugin loading.)

" Makes it easier to escape from the insert mode
inoremap jj <ESC>

" Disables the help when using F1
nnoremap <silent> <F1> <nop>

" space space for maximizing a window
nnoremap <expr> <silent> <space><space> ":vertical res<cr>:res<cr>"

" Makes all the windows to have the same size
nnoremap <space>= <c-w>=

" F10 | F11 to decrease and increase split window size
nnoremap <silent> <F10> :vertical resize -5<cr>
nnoremap <silent> <F11> :vertical resize +5<cr>
" F8 | F9 to decrease and increase split window size
nnoremap <silent> <F8> :resize -5<cr>
nnoremap <silent> <F9> :resize +5<cr>

" Alternating windows (c-j/c-k are taken by the quicker jumping below)
" CTRL-w h as CTRL-h
nnoremap <c-h> <c-w>h
" CTRL-w l as CTRL-l
nnoremap <c-l> <c-w>l

" Quicker jumping
map <c-j> 10j
map <c-k> 10k

" Terminal mode (e.g. the Claude panel in nvim): hop back to the editor
" without the <C-\><C-n> dance; double-Esc drops to terminal-normal mode
" (single Esc still reaches the terminal app after the timeout)
tnoremap <c-h> <C-\><C-n><C-w>h
tnoremap <c-l> <C-\><C-n><C-w>l
tnoremap <Esc><Esc> <C-\><C-n>

" Tasks
map <c-n> :call AddTask()<cr>
map <c-x> :call ToggleTask()<cr>

" Return hides the search highlighting and reloads buffers changed on disk
" (same checktime as AutoReloadBuffers in settings.vim)
nnoremap <silent> <cr> :noh<bar>checktime<cr>

" checktime is invalid in the command-line window (E11), where <cr> must
" keep executing the command under the cursor
augroup CmdwinReturn
  autocmd!
  autocmd CmdwinEnter * nnoremap <buffer> <cr> <cr>
augroup END

" ctrl l to insert a fat arrow
imap <c-l> <space>=><space>

" disable ctrl p to trigger keyword completion
imap <c-p> <nop>
imap <c-p><c-p> require 'pry'; binding.pry

" Rspec focus defining spec
imap <c-f><c-f> , focus:true

" JS console.log
imap <c-l><c-l> console.log(">>>", );

" Maps alternating from test to production code
map <silent> ,, :call OpenTestAlternate()<cr>
map <silent> mm :call OpenTestAlternateLib()<cr>

" FZF
map <leader>b :Buffers<cr>
map <leader>t :GFiles<cr>
map <leader><leader>f :Files<cr>

" ,s save all
map <leader>s :wa<cr>
nnoremap <silent> s <nop>

" CTAGS
map <leader>ct :call CTags()<cr>

map <leader>n :call RenameFile()<cr>

" ZZ saves all buffers and quits (default only writes+closes the current one)
nnoremap ZZ :xa<cr>

" Command typo aliases
command! -bang Qa qa<bang>
" :git blame -> :Git blame (only when git is the first word of the cmdline)
cnoreabbrev <expr> git (getcmdtype() ==# ':' && getcmdline() =~# '^git$') ? 'Git' : 'git'

" Tabs
nnoremap tc  :tabclose<CR>
nnoremap th  :tabfirst<CR>
nnoremap tj  :tabnext<CR>
nnoremap tk  :tabprev<CR>
nnoremap tl  :tablast<CR>
nnoremap tt  :tabedit<Space>
nnoremap tn  :tabnew<CR>
nnoremap tm  :tabm<Space>
