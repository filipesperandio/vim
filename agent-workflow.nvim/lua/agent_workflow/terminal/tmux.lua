local M = {}

function M.new(runner, opts)
  local adapter = { name = 'tmux', supports = { status = false, events = false } }

  function adapter.list_agents() error('not implemented') end
  function adapter.split(cwd, cmd, opts) error('not implemented') end
  function adapter.send(target, text, opts) error('not implemented') end
  function adapter.focus(target) error('not implemented') end
  function adapter.status(target) error('not implemented') end
  function adapter.events(on_event) error('not implemented') end

  return adapter
end

return M
