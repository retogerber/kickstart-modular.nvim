-- Run from the repository root with: nvim --headless -u NONE -l tests/avante_sandbox.lua
local tools = {
  _tools = { { name = 'run_python' } },
  get_tool_names = function() return { 'bash', 'run_python', 'write_to_file', 'delete_path', 'new_tool' } end,
}
local allow = true
local confirmation_allowed = true
local confirmations = {}
local helpers = {
  has_permission_to_access = function() return allow end,
  confirm = function(_, callback, _, context, name)
    confirmations[#confirmations + 1] = { context = context, name = name }
    if confirmation_allowed then callback(true) else callback(false, 'declined') end
  end,
}
local config = { behaviour = {} }
package.preload['avante.llm_tools'] = function() return tools end
package.preload['avante.llm_tools.helpers'] = function() return helpers end
package.preload['avante.config'] = function() return config end
package.preload['avante.utils'] = function()
  return { filesystem = { resolve_project_path = function(path) return path end } }
end

local system, schedule, executable, isdirectory = vim.system, vim.schedule, vim.fn.executable, vim.fn.isdirectory
vim.schedule = function(callback) callback() end
vim.fn.executable = function() return 1 end
vim.fn.isdirectory = function() return 1 end
local invoked, process_result
vim.system = function(args, opts, callback)
  invoked = { args, opts }
  callback(process_result)
end
dofile('lua/custom/avante_sandbox.lua').setup()

for _, name in ipairs { 'write_to_file', 'delete_path', 'new_tool', 'replace_in_file', 'create' } do
  assert(vim.tbl_contains(config.behaviour.auto_approve_tool_permissions, name))
end
for _, name in ipairs { 'bash', 'run_python' } do
  assert(not vim.tbl_contains(config.behaviour.auto_approve_tool_permissions, name))
end
local approved = false
for _, name in ipairs { 'new_tool', 'replace_in_file', 'create' } do
  approved = false
  helpers.confirm(name, function(ok) approved = ok end, nil, {}, name)
  assert(approved and #confirmations == 0)
end
local context = { always_yes = true, other = 'preserved' }
for _, name in ipairs { 'bash', 'run_python' } do
  approved = false
  helpers.confirm(name, function(ok) approved = ok end, nil, context, name)
  local call = confirmations[#confirmations]
  assert(approved and call.name == name and not call.context.always_yes and call.context.other == 'preserved')
  assert(context.always_yes)
end
helpers.confirm('unrelated', function() end, nil, context)
assert(confirmations[#confirmations].name == nil and confirmations[#confirmations].context == context)

local result, err
local opts = { on_complete = function(value, error) result, err = value, error end, session_ctx = { always_yes = true } }
process_result = { code = 0, stdout = 'ok\n', stderr = '' }
local code = "print('first')\n" .. string.rep('x', 3000) .. "\nprint('last')\n"
local input = { path = '/project', code = code }
tools.run_python(input, opts)
assert(invoked == nil)
local buf = vim.api.nvim_get_current_buf()
local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
assert(lines[2]:find('/project', 1, true))
assert(table.concat(vim.list_slice(lines, 6), '\n') == code)
assert(not vim.bo[buf].modifiable)
vim.api.nvim_win_set_cursor(0, { 7, 0 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<C-e>', true, false, true), 'xt', false)
assert(vim.fn.winsaveview().skipcol > 0)
input.code = 'print("changed")'
vim.api.nvim_feedkeys('y', 'xt', false)
assert(result == 'ok\n' and err == nil)
assert(opts.session_ctx.always_yes)
assert(vim.deep_equal(invoked[1], { 'python3', '-c', code }))
assert(invoked[2].cwd == '/project' and invoked[2].timeout == 30000)
invoked = nil
tools.run_python({ path = '/project', code = 'print(1)' }, opts)
vim.api.nvim_feedkeys('n', 'xt', false)
assert(invoked == nil and result == nil and err:find('declined', 1, true))
tools.run_python({ path = '/project', code = 'print(2)' }, opts)
vim.api.nvim_win_close(vim.api.nvim_get_current_win(), true)
assert(invoked == nil and result == nil and err:find('declined', 1, true))
process_result = { code = 1, stdout = '', stderr = 'failure' }
tools.run_python({ path = '/project', code = 'raise Exception()' }, opts)
vim.api.nvim_feedkeys('y', 'xt', false)
assert(result == nil and err:find('failure', 1, true))
allow = false
result, err = tools.run_python({ path = '/outside', code = 'print(1)' }, opts)
assert(result == nil and err:find('No permission', 1, true))
assert(tools._tools[1].description:find('sandbox', 1, true))
vim.system, vim.schedule, vim.fn.executable, vim.fn.isdirectory = system, schedule, executable, isdirectory
