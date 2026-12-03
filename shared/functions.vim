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

" Open the PR under the cursor (#123, or a github.com/.../pull/123 link) in Graphite.
" The repo comes from the file's git remote, or from the `repo:` line of the
" nearest agent-workflow _index.md when the file lives outside a GitHub repo.
function! s:GithubSlug(dir)
  let l:remote = trim(system('git -C ' . shellescape(a:dir) . ' remote get-url origin 2>/dev/null'))
  return matchstr(l:remote, 'github\.com[:/]\zs[^/]\+/[^/]\{-}\ze\%(\.git\)\=$')
endfunction

function! s:PullRequestAtCursor()
  let l:line = getline('.')
  let l:col = col('.')
  let l:start = 0
  while 1
    let l:match = matchstrpos(l:line, 'github\.com/[^/]\+/[^/]\+/pull/\d\+\|#\d\+', l:start)
    if l:match[1] < 0
      return ''
    endif
    if l:col > l:match[1] && l:col <= l:match[2]
      return l:match[0]
    endif
    let l:start = l:match[2]
  endwhile
endfunction

function! OpenGraphitePR()
  let l:ref = s:PullRequestAtCursor()
  if l:ref ==# ''
    echohl WarningMsg | echo 'No PR reference (#123) under the cursor' | echohl None
    return
  endif
  let l:parts = matchlist(l:ref, 'github\.com/\([^/]\+/[^/]\+\)/pull/\(\d\+\)')
  if !empty(l:parts)
    let [l:slug, l:number] = [l:parts[1], l:parts[2]]
  else
    let l:number = l:ref[1:]
    let l:slug = s:GithubSlug(expand('%:p:h'))
    if l:slug ==# ''
      let l:index = findfile('_index.md', expand('%:p:h') . ';')
      let l:repo = l:index ==# '' ? '' : matchstr(join(readfile(l:index), "\n"), '\nrepo:\s*\zs[^\n]\+')
      let l:slug = l:repo ==# '' ? '' : s:GithubSlug(expand(trim(l:repo)))
    endif
  endif
  if l:slug ==# ''
    echohl WarningMsg | echo 'No GitHub remote found for this file' | echohl None
    return
  endif
  let l:url = 'https://app.graphite.com/github/pr/' . l:slug . '/' . l:number
  call system((has('mac') ? 'open ' : 'xdg-open ') . shellescape(l:url))
  echo 'Opened ' . l:url
endfunction

nnoremap <silent> <leader>gt :call OpenGraphitePR()<cr>
