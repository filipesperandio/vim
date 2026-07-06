" vim: syntax=vim

function! ExtractUrl()
  let line = getline('.')
  let url = match(line, '/.*([A-Za-z]+:\/\/[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_:%&;\?\#\/.=]+)/\1')
  echo url
endfunction
command! ExtractUrl call ExtractUrl()


function! AddTask()
  exec ':normal! o' . '- [ ] '
  :startinsert!
endfunction

function! ToggleTask()
  let line = getline('.')
  let done = match(line, '- \[x\]*') != -1
  :echo done
  if done
    exec ':s/\[x\]/\[ \]/'
  else
    exec ':s/\[ \]/\[x\]/'
  endif
endfunction

command! AddTask call AddTask()
command! ToggleTask call ToggleTask()

function! OldHash()
  exec ':s/\(\w*\):/"\1" =>/'
endfunction
command! OldHash call OldHash()

function! CTags()
 exec '!ctags -R --languages=ruby,javascript --exclude=node_modules --exclude="src/lib/**/*" --exclude=.git --exclude=log . $(bundle list --paths)'
endfunction

function! Smart_TabComplete()
  let line = getline('.')                         " current line

  let substr = strpart(line, -1, col('.')+1)      " from the start of the current
                                                  " line to one character right
                                                  " of the cursor
  let substr = matchstr(substr, "[^ \t]*$")       " word till cursor
  if (strlen(substr)==0)                          " nothing to match on empty string
    return "\<tab>"
  endif
  let has_period = match(substr, '\.') != -1      " position of period, if any
  let has_slash = match(substr, '\/') != -1       " position of slash, if any
  if (!has_period && !has_slash)
    return "\<C-X>\<C-P>"                         " existing text matching
  elseif ( has_slash )
    return "\<C-X>\<C-F>"                         " file matching
  else
    return "\<C-X>\<C-O>"                         " plugin matching
  endif
endfunction

" TAB for word completion
function! Tab_Or_Complete()
  if col('.')>1 && strpart( getline('.'), col('.')-2, 3 ) =~ '^\w'
    return "\<C-N>"
  else
    return "\<Tab>"
  endif
endfunction
inoremap <Tab> <C-R>=Tab_Or_Complete()<CR>
set dictionary="/usr/dict/words"


""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
" Rename current file (copied from grb https://github.com/garybernhardt/dotfiles/blob/master/.vimrc)
""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
function! RenameFile()
  let old_name = expand('%')
  let new_name = input('New file name: ', expand('%'))
  if new_name != '' && new_name != old_name
    exec ':saveas ' . new_name
    exec ':silent !rm ' .old_name
    redraw!
  endif
endfunction

""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
" Switch between test and production code (copied from grb https://github.com/garybernhardt/dotfiles/blob/master/.vimrc)
""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
function! OpenTestAlternateLib()
  let new_file = AlternateForCurrentFileLib()
  exec ':e ' . new_file
endfunction
function! AlternateForCurrentFileLib()
  let current_file = expand("%")
  let new_file = current_file
  let in_spec = match(current_file, '^spec/') != -1
  let going_to_spec = !in_spec
  if going_to_spec
    let new_file = substitute(new_file, '^lib/', '', '')
    let new_file = substitute(new_file, '\.e\?rb$', '_spec.rb', '')
    let new_file = 'spec/' . new_file
  else
    let new_file = substitute(new_file, '_spec\.rb$', '.rb', '')
    let new_file = substitute(new_file, '^spec/', '', '')
    let new_file = 'lib/' . new_file
  endif
  return new_file
endfunction

function! OpenTestAlternate()
  let new_file = AlternateForCurrentFile()
  exec ':e ' . new_file
endfunction
function! AlternateForCurrentFile()
  let current_file = expand("%")
  let new_file = current_file
  let in_spec = match(current_file, '^spec/') != -1
  let going_to_spec = !in_spec
  let view_file = match(current_file, '\<views\>') != -1
  let lib_file = match(current_file, '\<lib\>') != -1
  let in_app = match(current_file, '\<controllers\>') != -1 ||
             \  match(current_file, '\<models\>') != -1 ||
             \  match(current_file, '\<presenters\>') != -1 ||
             \  match(current_file, '\<views\>') != -1 ||
             \  match(current_file, '\<helpers\>') != -1 ||
             \  match(current_file, '\<jobs\>') != -1 ||
             \  match(current_file, '\<core\>') != -1 ||
             \  match(current_file, '\<middleware\>') != -1 ||
             \  match(current_file, '\<persistence\>') != -1 ||
             \  match(current_file, '\<delivery\>') != -1
  if going_to_spec
    if lib_file
      let new_file = substitute(new_file, '^lib/', '', '')
    end
    if in_app
      let new_file = substitute(new_file, '^app/', '', '')
    end
    if view_file
      let new_file = substitute(new_file, '\.slim$', '\.slim_spec.rb', '')
    else
      let new_file = substitute(new_file, '\.e\?rb$', '_spec.rb', '')
    end
    let new_file = 'spec/' . new_file
  else
    if view_file
      let new_file = substitute(new_file, '\.slim_spec.rb$', '\.slim', '')
    else
      let new_file = substitute(new_file, '_spec\.rb$', '.rb', '')
    end
    let new_file = substitute(new_file, '^spec/', '', '')
    if in_app
      let new_file = 'app/' . new_file
    end
  endif
  return new_file
endfunction

function! FormatSQL()
  exec ":%!sqlformat --reindent --keywords upper --identifiers lower -"
endfunction

function! Rubocop()
  exec ":!bin/rubocop -x %"
endfunction

function! FormatFile()
  if match(expand("%"), '.sql') != -1
    call FormatSQL()
  elseif match(expand("%"), '.rb') != -1
    call Rubocop()
  else
    exec ":Prettier"
  endif
endfunction

" Format File
map <silent> <leader>f :call FormatFile()<cr>
