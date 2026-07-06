" vim: syntax=vim
" Run the current test file in a tmux pane.
"
"   normal ,r  ->  save all + run the current test file
"                  *_spec.rb   -> RAILS_ENV=test bundle exec rspec {path}
"                                 (pane is expected to be a docker bash
"                                 sitting in core/, so the core/ prefix is
"                                 stripped when the cwd has a core/ subdir)
"                  *test.ts[x] -> bun run test {path}
"                                 (pane runs natively from frontend/;
"                                 frontend/ prefix stripped likewise)
"                  Outside a monorepo cwd (no core/ or frontend/ subdirs)
"                  paths are sent as-is for the pane's current dir.
"   normal ,1  ->  save all + repeat the pane's last command (sends !!)
"
" Target pane: 1 by default; pin another with :TestPane {n}
" (:TestPane shows the current target).

function! TestPane()
  return get(g:, 'test_pane', 1)
endfunction

function! s:TestPaneCommand(arg)
  if !empty(a:arg)
    let g:test_pane = a:arg
    echo 'Test pane pinned to ' . a:arg
  else
    echo 'Test pane: ' . TestPane() . (exists('g:test_pane') ? ' (pinned)' : ' (default)')
  endif
endfunction
command! -nargs=? TestPane call s:TestPaneCommand(<q-args>)

function! s:SendToTestPane(command)
  let target = TestPane()
  call system('tmux send-keys -t ' . target . ' -l ' . shellescape(a:command))
  call system('tmux send-keys -t ' . target . ' C-m')
endfunction

function! s:PathWithin(dir)
  let path = expand('%:.')
  if isdirectory(a:dir)
    return substitute(path, '^' . a:dir . '/', '', '')
  endif
  return path
endfunction

function! s:TestCommand()
  let file = expand('%:.')
  if file =~# '_spec\.rb$'
    return 'RAILS_ENV=test bundle exec rspec ' . s:PathWithin('core')
  elseif file =~# 'test\.tsx\?$'
    return 'bun run test ' . s:PathWithin('frontend')
  endif
  throw 'Not a test file: ' . file
endfunction

function! TmuxRunTest()
  wa
  call s:SendToTestPane(s:TestCommand())
endfunction

function! TmuxRepeatLastCommand()
  wa
  call s:SendToTestPane('!!')
endfunction

nnoremap <silent> <leader>r :call TmuxRunTest()<cr>
nnoremap <silent> <leader>1 :call TmuxRepeatLastCommand()<cr>
