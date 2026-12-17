local M = {}

local function confirm_python(code, cwd, callback)
  local buf = vim.api.nvim_create_buf(false, true)
  local lines = {
    'Review Python code before running it in the sandbox.',
    'Working directory: ' .. vim.inspect(cwd),
    'Scroll with j/k or Ctrl-e/Ctrl-y. Press y to run, n or q to reject.',
    '',
    'Python code:',
  }
  vim.list_extend(lines, vim.split(code, '\n', { plain = true }))
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = 'wipe'

  local width = math.max(1, vim.o.columns - 4)
  local height = math.max(1, vim.o.lines - 6)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor',
    row = 1,
    col = 1,
    width = width,
    height = height,
    border = 'rounded',
    title = ' Python approval ',
  })
  vim.wo[win].wrap = true
  vim.wo[win].smoothscroll = true
  vim.cmd.stopinsert()
  local settled = false
  local function finish(approved)
    if settled then return end
    settled = true
    if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
    callback(approved)
  end
  vim.api.nvim_create_autocmd('WinClosed', {
    pattern = tostring(win),
    once = true,
    callback = function() finish(false) end,
  })
  vim.keymap.set('n', 'y', function() finish(true) end, { buffer = buf, nowait = true })
  for _, key in ipairs { 'n', 'q', '<Esc>' } do
    vim.keymap.set('n', key, function() finish(false) end, { buffer = buf, nowait = true })
  end
end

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

    local code = input.code
    confirm_python(code, cwd, function(ok)
      if not ok then
        opts.on_complete(nil, 'User declined Python execution')
        return
      end
      local started, err = pcall(vim.system, { 'python3', '-c', code }, { cwd = cwd, text = true, timeout = 30000 }, function(result)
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
    end)
  end
end

return M
