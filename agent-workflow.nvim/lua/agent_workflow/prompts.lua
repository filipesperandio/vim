local skill = require('agent_workflow.skill')

local M = {}

function M.skill_prefix(kind)
  return (kind == 'codex' and '$' or '/') .. 'agent-workflow '
end

local function compose(kind, ...)
  return M.skill_prefix(kind) .. table.concat({ ... }, ' ')
end

local function follow(reference)
  return string.format('Follow %s.', skill.reference(reference))
end

local function ultracode(opts)
  return (opts.ultra_code and opts.kind ~= 'codex') and 'Use ultracode.' or nil
end

function M.pair(opts)
  return compose(opts.kind,
    string.format('Pair with me on task %d ("%s") of %s, one step at a time.', opts.task.index, opts.task.title, opts.tasks_path),
    follow('pair'))
end

function M.ask(opts)
  local request = opts.request ~= nil and vim.trim(opts.request) or ''
  if request == '' then
    request = 'Act on what it says: answer it or make the change it asks for, in the files.'
  end
  return compose(opts.kind, string.format('Look at %s:L%d-L%d. %s', opts.path, opts.from, opts.to, request))
end

function M.factory_change(opts)
  return compose(opts.kind,
    string.format('Work through the change in %s on your own until every task is done or you are blocked.', opts.change_dir),
    follow('factory'),
    string.format('Record decisions in %s.', vim.fs.joinpath(opts.change_dir, 'decisions.md')),
    ultracode(opts))
end

function M.factory_request(opts)
  return compose(opts.kind,
    string.format('Work on this on your own until it is done or you are blocked: %s (started from %s:%d).', vim.trim(opts.request), opts.path, opts.lnum),
    follow('factory'),
    ultracode(opts))
end

function M.resolve_note(note, kind)
  return compose(kind, string.format('Resolve the note at %s:%d.', note.path, note.lnum), follow('notes'))
end

function M.resolve_file(path, kind)
  return compose(kind, string.format('Resolve every >> note in %s.', path), follow('notes'))
end

return M
