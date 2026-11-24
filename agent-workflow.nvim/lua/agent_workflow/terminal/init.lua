local M = {}

function M.detect(env, runner)
  env = env or vim.env
  runner = runner or require('agent_workflow.runner').default
  if env.TMUX and env.TMUX ~= '' then
    return require('agent_workflow.terminal.tmux').new(runner)
  end
  if env.REX_BLOCK and env.REX_BLOCK ~= '' then
    return require('agent_workflow.terminal.rex').new(runner, { env = env })
  end
end

return M
