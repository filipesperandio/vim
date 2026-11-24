local M = {}

local function task_ref(tasks_path, task)
  return string.format('task %d ("%s") of %s', task.index, task.title, tasks_path)
end

local function tour(task)
  return string.format('a tour under the task (a "## Tour: %s" heading and a list of relative links with a short note each)', task.title)
end

local function decisions_path(tasks_path)
  return vim.fs.joinpath(vim.fs.dirname(tasks_path), 'decisions.md')
end

function M.pair(opts)
  return table.concat({
    string.format('Pair with me on %s, one step at a time.', task_ref(opts.tasks_path, opts.task)),
    'For each step: write what, why and which files under the task, make the change, write '
      .. tour(opts.task)
      .. ', set the task to PENDING and wait for my notes.',
  }, ' ')
end

function M.factory(opts)
  local sentences = {
    string.format('Work on %s on your own until it is done or you are blocked; do not wait for me.', task_ref(opts.tasks_path, opts.task)),
    'Create a git worktree for it and add "session: <your session id> · worktree: <its path>" to the task\'s meta line, keeping the keys already there.',
    'Set the task to IN_PROGRESS, then to DONE (and tick its checkbox) or PENDING with a "Result:" line and ' .. tour(opts.task) .. '.',
    string.format('Record decisions in %s.', decisions_path(opts.tasks_path)),
  }
  if opts.ultra_code and opts.kind ~= 'codex' then
    table.insert(sentences, 'Use ultracode.')
  end
  return table.concat(sentences, ' ')
end

local resolution = 'edit the files it asks for (and decisions.md or corrections.md of the change when it applies), then delete the note.'

function M.resolve_note(note)
  return string.format('Resolve the note at %s:%d: %s', note.path, note.lnum, resolution)
end

function M.resolve_file(path)
  return string.format('Resolve every >> note in %s: for each one, %s', path, resolution)
end

return M
