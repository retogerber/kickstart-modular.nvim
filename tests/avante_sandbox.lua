-- Run from the repository root with: nvim --headless -u NONE -l tests/avante_sandbox.lua
local tools = { _tools = { { name = 'run_python' } } }
local allow = true
package.preload['avante.llm_tools'] = function() return tools end
package.preload['avante.llm_tools.helpers'] = function()
  return {
    has_permission_to_access = function() return allow end,
    confirm = function(_, callback) callback(true) end,
  }
end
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

local result, err
local opts = { on_complete = function(value, error) result, err = value, error end, session_ctx = {} }
process_result = { code = 0, stdout = 'ok\n', stderr = '' }
tools.run_python({ path = '/project', code = 'print(1)' }, opts)
assert(result == 'ok\n' and err == nil)
assert(vim.deep_equal(invoked[1], { 'python3', '-c', 'print(1)' }))
assert(invoked[2].cwd == '/project' and invoked[2].timeout == 30000)
process_result = { code = 1, stdout = '', stderr = 'failure' }
tools.run_python({ path = '/project', code = 'raise Exception()' }, opts)
assert(result == nil and err:find('failure', 1, true))
allow = false
result, err = tools.run_python({ path = '/outside', code = 'print(1)' }, opts)
assert(result == nil and err:find('No permission', 1, true))
assert(tools._tools[1].description:find('sandbox', 1, true))
vim.system, vim.schedule, vim.fn.executable, vim.fn.isdirectory = system, schedule, executable, isdirectory
