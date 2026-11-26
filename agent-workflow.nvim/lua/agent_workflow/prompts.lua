local skill = require('agent_workflow.skill')

local M = {}

local function task_ref(tasks_path, task)
  return string.format('task %d ("%s") of %s', task.index, task.title, tasks_path)
end

local function rules(mode)
  return string.format('Follow %s and the agent-workflow skill (%s).', skill.reference(mode), skill.path('SKILL.md'))
end

local function decisions_path(tasks_path)
  return vim.fs.joinpath(vim.fs.dirname(tasks_path), 'decisions.md')
end

function M.pair(opts)
  return string.format('Pair with me on %s, one step at a time. %s', task_ref(opts.tasks_path, opts.task), rules('pair'))
end

function M.factory(opts)
  local text = string.format('Work on %s on your own until it is done or you are blocked. %s Record decisions in %s.',
    task_ref(opts.tasks_path, opts.task), rules('factory'), decisions_path(opts.tasks_path))
  if opts.ultra_code and opts.kind ~= 'codex' then
    text = text .. ' Use ultracode.'
  end
  return text
end

function M.resolve_note(note)
  return string.format('Resolve the note at %s:%d. Follow %s.', note.path, note.lnum, skill.reference('notes'))
end

function M.resolve_file(path)
  return string.format('Resolve every >> note in %s. Follow %s.', path, skill.reference('notes'))
end

return M
