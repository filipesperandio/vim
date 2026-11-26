local M = {}

local root = vim.fs.joinpath(
  vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p'))))),
  'skill', 'agent-workflow'
)

function M.path(relative)
  return vim.fs.joinpath(root, relative)
end

function M.reference(name)
  return M.path('references/' .. name .. '.md')
end

function M.template(name, vars)
  local file = M.path('templates/' .. name .. '.md')
  if not vim.uv.fs_stat(file) then
    error('skill: no template ' .. name, 0)
  end
  return vim.tbl_map(function(line)
    return (line:gsub('{{(%w+)}}', function(key) return vars[key] or '' end))
  end, vim.fn.readfile(file))
end

return M
