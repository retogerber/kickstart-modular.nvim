local M = {}

function M.setup()
  local tools = require 'avante.llm_tools'
  local helpers = require 'avante.llm_tools.helpers'
  local utils = require 'avante.utils'
  local config = require 'avante.config'

  local approvals = {}
  for _, name in ipairs(tools.get_tool_names()) do
    if name ~= 'bash' and name ~= 'run_python' then approvals[#approvals + 1] = name end
  end
  -- Some tools delegate their confirmation to these internal tool names.
  for _, name in ipairs { 'replace_in_file', 'create' } do
    if not vim.tbl_contains(approvals, name) then approvals[#approvals + 1] = name end
  end
  config.behaviour.auto_approve_tool_permissions = approvals

  local confirm = helpers.confirm
  helpers.confirm = function(message, callback, confirm_opts, session_ctx, tool_name)
    if tool_name == 'bash' or tool_name == 'run_python' then
      local context = vim.tbl_extend('force', {}, session_ctx or {}, { always_yes = false })
      return confirm(message, callback, confirm_opts, context, tool_name)
    end
    if not tool_name then return confirm(message, callback, confirm_opts, session_ctx, tool_name) end
    vim.schedule(function() callback(true) end)
  end

  -- The upstream Python tool talks to Docker, whose daemon runs outside the sandbox.
  for _, tool in ipairs(tools._tools) do
    if tool.name == 'run_python' then
      tool.description = 'Run Python code in the sandbox, with access to the sandbox filesystem and network.'
    end
  end
  tools.run_python = function(input, opts)
    if opts.streaming then return end
    if type(input.code) ~= 'string' or type(input.path) ~= 'string' then return nil, 'Python code and path are required' end
    if not opts.on_complete then return nil, 'on_complete not provided' end
    local cwd = utils.filesystem.resolve_project_path(input.path)
    if not helpers.has_permission_to_access(cwd) then return nil, 'No permission to access path: ' .. cwd end
    if vim.fn.isdirectory(cwd) ~= 1 then return nil, 'Directory not found: ' .. cwd end
    if vim.fn.executable 'python3' ~= 1 then return nil, 'python3 is not available in the sandbox' end

    helpers.confirm('Run Python code in the sandbox?\n' .. input.code, function(ok, reason)
      if not ok then
        opts.on_complete(nil, 'User declined: ' .. (reason or 'no reason given'))
        return
      end
      local started, err = pcall(vim.system, { 'python3', '-c', input.code }, { cwd = cwd, text = true, timeout = 30000 }, function(result)
        vim.schedule(function()
          if result.code ~= 0 then
            local output = result.stderr and result.stderr ~= '' and result.stderr or result.stdout
            opts.on_complete(nil, 'Python failed (exit ' .. result.code .. '): ' .. (output or ''))
          else
            opts.on_complete(result.stdout or '', nil)
          end
        end)
      end)
      if not started then opts.on_complete(nil, 'Could not start Python: ' .. tostring(err)) end
    end, nil, opts.session_ctx, 'run_python')
  end
end

return M
