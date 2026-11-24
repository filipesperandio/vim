local M = {}

M.STATUSES = { 'START', 'IN_PROGRESS', 'PENDING', 'DONE' }

function M.parse_line(line) error('not implemented') end
function M.parse(lines) error('not implemented') end
function M.at(tasks, lnum) error('not implemented') end
function M.find(tasks, query) error('not implemented') end
function M.render(task) error('not implemented') end
function M.update(lines, task, changes) error('not implemented') end
function M.read(path) error('not implemented') end
function M.update_file(path, task_line, changes) error('not implemented') end
function M.update_buffer(bufnr, task_line, changes) error('not implemented') end

return M
