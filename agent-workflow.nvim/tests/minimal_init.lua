local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')

vim.opt.runtimepath = { root, vim.env.VIMRUNTIME }
vim.opt.packpath = { vim.env.VIMRUNTIME }
vim.opt.shadafile = 'NONE'
vim.opt.swapfile = false
package.path = table.concat({ root .. '/tests/?.lua', package.path }, ';')
