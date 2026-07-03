" vim: syntax=vim
" Plugin settings and mappings shared by vim and nvim.
" Declarations live in ~/.vim/plugins.vim (vim-plug) and
" ~/.vim/nvim/lua/plugins.lua (lazy.nvim) — keep both in sync.

" fzf
let g:fzf_preview_window = []

" NERDTree
nnoremap <silent> <F7> :NERDTreeToggle<cr>:NERDTreeFind<cr>
nmap <S-F7> :NERDTreeClose<CR>

" ack.vim — backed by ag
let g:ackprg = 'ag --vimgrep'
cnoreabbrev ag Ack!

" fugitive
map <leader>gb :Git blame<cr>

" closetag
let g:closetag_html_style=1

" rubocop
let g:vimrubocop_keymap = 0
nmap <leader>e :RuboCop<cr>

" airline
let g:airline_section_b = ''
let g:airline_section_y = ''
let g:airline_left_sep = ''
let g:airline_right_sep = ''

" markdown-preview: refresh on save / leaving insert mode instead of on move
let g:mkdp_refresh_slow = 1

" gruvbox (colorscheme applied at the end of each entry point)
let g:gruvbox_contrast_dark = 'hard'
let g:gruvbox_hls_cursor = 'yellow'
