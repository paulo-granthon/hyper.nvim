-- This copy of hyper.nvim is archived: the plugin moved to c0dorna/hyper.nvim.
-- Tells each user once, at startup, and on request with `:Hyper deprecated`.
local M = {}

M.plugin = 'hyper.nvim'
M.command = 'Hyper'
M.old = 'paulo-granthon/' .. M.plugin
M.new = 'c0dorna/' .. M.plugin

local shown = false

--- Whether Neovim has finished starting; replaced in tests.
function M._started()
  return vim.v.vim_did_enter == 1
end

--- The one-line notice: the longest wording that fits the message area (v:echospace, the width
--- left beside the ruler), since a longer one stops startup at "Press ENTER".
---@param width integer? columns available, v:echospace by default
---@return string
function M.notice(width)
  width = width or vim.v.echospace
  local wordings = {
    ('%s has moved to github.com/%s; only that address gets updates (:%s deprecated)'):format(
      M.plugin,
      M.new,
      M.command
    ),
    ('%s moved: %s gets the updates (:%s deprecated)'):format(M.plugin, M.new, M.command),
    ('%s moved to %s (:%s deprecated)'):format(M.plugin, M.new, M.command),
  }
  for _, text in ipairs(wordings) do
    if #text <= width then
      return text
    end
  end
  return wordings[#wordings]
end

---@return string[]
function M.details()
  return {
    ('%s has moved to https://github.com/%s, and only that address gets updates.'):format(M.plugin, M.new),
    ("In your plugin spec, change '%s' to '%s'."):format(M.old, M.new),
    'lazy.nvim clones the new address on the next :Lazy update. This copy is archived.',
  }
end

--- The file whose presence means the notice was shown on this machine.
---@return string
function M.record_path()
  return vim.fn.stdpath('state') .. '/' .. M.plugin .. '/moved-notice-shown'
end

local function record()
  pcall(function()
    local path = M.record_path()
    vim.fn.mkdir(vim.fn.fnamemodify(path, ':h'), 'p')
    local file = io.open(path, 'w')
    if file then
      file:write(M.new .. '\n')
      file:close()
    end
  end)
end

--- Shows the one-line notice unless it was shown before, in this session or on this machine.
---@return boolean shown whether the notice is shown now
function M.warn_once()
  if shown or (vim.uv or vim.loop).fs_stat(M.record_path()) then
    return false
  end
  shown = true
  local function show()
    -- a broken notification plugin must not turn this into an error at every start
    pcall(vim.notify, M.notice(), vim.log.levels.WARN)
    record()
  end
  if M._started() then
    vim.schedule(show)
  else
    -- during startup the message would be wiped by the first screen
    vim.api.nvim_create_autocmd('VimEnter', { once = true, callback = vim.schedule_wrap(show) })
  end
  return true
end

--- Prints where the plugin moved and how to switch; it stays in :messages.
function M.show_details()
  vim.api.nvim_echo({ { table.concat(M.details(), '\n'), 'WarningMsg' } }, true, {})
end

function M.setup()
  pcall(vim.api.nvim_create_user_command, M.command, function(opts)
    if opts.args == 'deprecated' then
      return M.show_details()
    end
    vim.notify('Usage: :' .. M.command .. ' deprecated', vim.log.levels.INFO)
  end, {
    nargs = '?',
    complete = function()
      return { 'deprecated' }
    end,
    desc = M.plugin .. ' moved to ' .. M.new,
  })
  M.warn_once()
end

return M
