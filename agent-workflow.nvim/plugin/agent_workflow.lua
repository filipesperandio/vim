if vim.g.loaded_agent_workflow then
  return
end
vim.g.loaded_agent_workflow = true

vim.api.nvim_create_user_command('AgentWorkflow', function(args)
  require('agent_workflow').run(unpack(args.fargs))
end, {
  nargs = '+',
  desc = 'Agent workflow actions',
  complete = function(lead, line)
    if #vim.split(line, '%s+', { trimempty = true }) > (lead == '' and 1 or 2) then
      return {}
    end
    return vim.tbl_filter(function(name)
      return vim.startswith(name, lead)
    end, require('agent_workflow').subcommands())
  end,
})
