-- Run from the repository root with: nvim --headless -u NONE -l tests/sandbox_lockfile.lua
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, 'p')
local stdpath = vim.fn.stdpath
vim.fn.stdpath = function(name)
  if name == 'state' then return temp end
  return stdpath(name)
end
for _, name in ipairs { 'options', 'pack', 'plugins', 'keymaps' } do
  package.loaded[name] = true
end
vim.env.AVANTE_SANDBOX_ACTIVE = nil
vim.opt.backup = true
vim.opt.writebackup = true
vim.opt.patchmode = '.orig'
dofile 'init.lua'
assert(vim.o.backup and vim.o.writebackup and vim.o.patchmode == '.orig')

vim.env.AVANTE_SANDBOX_ACTIVE = '1'

local supports_option = vim.fn.exists '+packlockfile' == 1
if supports_option then
  local original = temp .. '/original.json'
  vim.fn.writefile({ '{"plugins":{}}' }, original)
  vim.go.packlockfile = original
end
dofile 'init.lua'
assert(not vim.o.backup and not vim.o.writebackup and vim.o.patchmode == '')
local file = temp .. '/project-file'
vim.fn.writefile({ 'original' }, file)
local inode = vim.uv.fs_stat(file).ino
vim.cmd.edit(vim.fn.fnameescape(file))
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'modified' })
vim.cmd 'noautocmd write!'
assert(vim.deep_equal(vim.fn.readfile(file), { 'modified' }))
assert(vim.uv.fs_stat(file).ino == inode)
assert(vim.uv.fs_stat(file .. '~') == nil and vim.uv.fs_stat(file .. '.orig') == nil)
if supports_option then
  local sandbox_lock = temp .. '/nvim-pack-lock.json'
  assert(vim.go.packlockfile == sandbox_lock)
  assert(vim.deep_equal(vim.fn.readfile(sandbox_lock), { '{"plugins":{}}' }))
end
assert(vim.fn.delete(temp, 'rf') == 0)
