" vim: syntax=vim
" Send file references and selections to the tmux pane running Claude Code.
" References use Claude's @-mention format (@path#L10-25) and are written
" without Enter, so you switch over and type your question after them.
"
"   normal ,cc  ->  @path#L{line}
"   visual ,cc  ->  @path#L{start}-{end}
"   visual ,cb  ->  the selected text itself
"   normal ,cf  ->  @path
"
" Target pane: last Claude-looking pane in the current window, else the last
" Codex pane, or pin one
" with :ClaudePane {n} (:ClaudePane shows the target, :ClaudePane auto
" re-enables autodetection).

function! ClaudePane()
  if exists('g:claude_pane')
    return g:claude_pane
  endif
  if empty($TMUX)
    throw 'Not inside tmux'
  endif
  let panes = systemlist("tmux list-panes -F '#{pane_index} #{pane_current_command}'")
  let target = s:LastPaneRunning(panes, '\(claude\|\d\+\.\d\+\.\d\+\)')
  if empty(target)
    let target = s:LastPaneRunning(panes, 'codex')
  endif
  if empty(target)
    throw 'No Claude or Codex pane found in this window; pin one with :ClaudePane {n}'
  endif
  return target
endfunction

function! s:LastPaneRunning(panes, command)
  let matches = filter(copy(a:panes), {_, p -> p =~# '^\d\+ ' . a:command . '$'})
  return empty(matches) ? '' : split(matches[-1])[0]
endfunction

function! SendToClaude(text)
  call system('tmux send-keys -t ' . ClaudePane() . ' -l ' . shellescape(a:text))
endfunction

function! s:RelativePath()
  let path = expand('%:.')
  if empty(path)
    throw 'Buffer has no file name'
  endif
  return path
endfunction

function! SendClaudeFileRef()
  call SendToClaude('@' . s:RelativePath() . ' ')
endfunction

function! SendClaudeLineRef()
  call SendToClaude('@' . s:RelativePath() . '#L' . line('.') . ' ')
endfunction

function! SendClaudeRangeRef()
  let ref = '@' . s:RelativePath() . '#L' . line("'<") . '-' . line("'>")
  call SendToClaude(ref . ' ')
endfunction

function! SendClaudeSelection()
  let saved = @z
  try
    normal! gv"zy
    " bracketed paste keeps embedded newlines from submitting Claude's input;
    " pasted twice because Claude Code collapses a single paste into
    " '[Inserted X lines...]' — the second paste makes it expand
    let target = ClaudePane()
    call system('tmux load-buffer -', @z)
    call system('tmux paste-buffer -p -t ' . target)
    call system('tmux paste-buffer -d -p -t ' . target)
  finally
    let @z = saved
  endtry
endfunction

function! s:ClaudePaneCommand(arg)
  if a:arg ==# 'auto'
    unlet! g:claude_pane
    echo 'Claude pane: autodetect'
  elseif !empty(a:arg)
    let g:claude_pane = a:arg
    echo 'Claude pane pinned to ' . a:arg
  else
    echo 'Claude pane: ' . ClaudePane() . (exists('g:claude_pane') ? ' (pinned)' : ' (autodetected)')
  endif
endfunction
command! -nargs=? ClaudePane call s:ClaudePaneCommand(<q-args>)

nnoremap <silent> <leader>cc :call SendClaudeLineRef()<cr>
xnoremap <silent> <leader>cc :<c-u>call SendClaudeRangeRef()<cr>
xnoremap <silent> <leader>cb :<c-u>call SendClaudeSelection()<cr>
nnoremap <silent> <leader>cf :call SendClaudeFileRef()<cr>
