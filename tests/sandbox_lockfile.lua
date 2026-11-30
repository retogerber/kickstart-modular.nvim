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
vim.env.AVANTE_SANDBOX_ACTIVE = '1'

local supports_option = vim.fn.exists '+packlockfile' == 1
if supports_option then
  local original = temp .. '/original.json'
  vim.fn.writefile({ '{"plugins":{}}' }, original)
  vim.go.packlockfile = original
end
dofile 'init.lua'
if supports_option then
  local sandbox_lock = temp .. '/nvim-pack-lock.json'
  assert(vim.go.packlockfile == sandbox_lock)
  assert(vim.deep_equal(vim.fn.readfile(sandbox_lock), { '{"plugins":{}}' }))
end
assert(vim.fn.delete(temp, 'rf') == 0)
