-- Tests for the notice about the move to c0dorna. Run with:
--   nvim --headless --clean -l tests/moved_spec.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
package.path = root .. '/lua/?.lua;' .. root .. '/lua/?/init.lua;' .. package.path

local PLUGIN, CMD = 'hyper.nvim', 'Hyper'
local NOTICE = 'hyper.nvim has moved to github.com/c0dorna/hyper.nvim; '
  .. 'only that address gets updates (:Hyper deprecated)'
local DETAILS = {
  'hyper.nvim has moved to https://github.com/c0dorna/hyper.nvim, and only that address gets updates.',
  "In your plugin spec, change 'paulo-granthon/hyper.nvim' to 'c0dorna/hyper.nvim'.",
  'lazy.nvim clones the new address on the next :Lazy update. This copy is archived.',
}

local failed = 0
local function case(name, fn)
  vim.o.columns = 200
  local state = vim.fn.tempname()
  vim.fn.mkdir(state, 'p')
  vim.env.XDG_STATE_HOME = state
  package.loaded['hyper.moved'] = nil
  pcall(vim.api.nvim_del_user_command, CMD)
  local got = { notes = {}, echoes = {}, state = state }
  local notify, echo = vim.notify, vim.api.nvim_echo
  vim.notify = function(msg, level) table.insert(got.notes, { msg, level }) end
  vim.api.nvim_echo = function(chunks, history) table.insert(got.echoes, { chunks, history }) end
  local ok, err = pcall(fn, got)
  vim.wait(30, function() return false end) -- what the case scheduled runs while still captured
  vim.notify, vim.api.nvim_echo = notify, echo
  io.stdout:write((ok and 'ok    ' or 'FAIL  ') .. name .. (ok and '' or '\n' .. tostring(err)) .. '\n')
  if not ok then failed = failed + 1 end
end

local function moved(started)
  local m = require('hyper.moved')
  m._started = function() return started ~= false end
  return m
end
local function settle() vim.wait(30, function() return false end) end
local function eq(a, b, msg)
  assert(vim.deep_equal(a, b), (msg or '') .. ': expected ' .. vim.inspect(a) .. ', got ' .. vim.inspect(b))
end

case('notice text', function()
  eq(NOTICE, moved().notice(200), 'notice')
  eq(DETAILS, moved().details(), 'details')
end)

case('shows once, then never', function(got)
  local m = moved()
  eq(true, m.warn_once(), 'first call')
  settle()
  eq({ { NOTICE, vim.log.levels.WARN } }, got.notes, 'shown')
  assert(vim.uv.fs_stat(m.record_path()), 'record written at ' .. m.record_path())
  eq(got.state .. '/nvim/' .. PLUGIN .. '/moved-notice-shown', m.record_path(), 'record path')
  eq(false, m.warn_once(), 'second call')
  package.loaded['hyper.moved'] = nil
  eq(false, moved().warn_once(), 'after a reload')
  settle()
  eq(1, #got.notes, 'still one')
end)

case('once per session without a record', function(got)
  vim.fn.setfperm(got.state, 'r-xr-xr-x')
  local m = moved()
  eq(true, m.warn_once(), 'first')
  eq(false, m.warn_once(), 'second')
  settle()
  eq(1, #got.notes, 'one line')
  vim.fn.setfperm(got.state, 'rwxr-xr-x')
end)

case('deferred during startup', function(got)
  local m = moved(false)
  m.warn_once()
  settle()
  eq(0, #got.notes, 'nothing before VimEnter')
  vim.api.nvim_exec_autocmds('VimEnter', {})
  settle()
  eq(1, #got.notes, 'shown after VimEnter')
end)

case('details', function(got)
  moved().setup()
  vim.cmd(CMD .. ' deprecated')
  eq(1, #got.echoes, 'one echo')
  eq({ { { table.concat(DETAILS, '\n'), 'WarningMsg' } }, true }, got.echoes[1], 'echo')
end)

case('usage', function(got)
  moved().setup()
  vim.cmd(CMD)
  vim.cmd(CMD .. ' nope')
  local last = { got.notes[#got.notes - 1][1], got.notes[#got.notes][1] }
  eq({ 'Usage: :Hyper deprecated', 'Usage: :Hyper deprecated' }, last, 'usage')
  eq({ 'deprecated' }, vim.fn.getcompletion(CMD .. ' ', 'cmdline'), 'completion')
end)

case('colorscheme reapplied', function(got)
  package.loaded['hyper'] = nil
  require('hyper.moved')._started = function() return true end
  for _ = 1, 3 do
    require('hyper').load()
  end
  settle()
  eq(1, #got.notes, 'one line: ' .. vim.inspect(got.notes))
end)

case('fits narrow screens', function(got)
  vim.o.columns = 80
  local m = moved()
  m.warn_once()
  vim.wait(30, function() return false end)
  local line = got.notes[1][1]
  assert(#line <= vim.v.echospace, 'longer than the message area (' .. vim.v.echospace .. '): ' .. #line)
  assert(line:find('c0dorna/hyper.nvim', 1, true) and line:find(':Hyper deprecated', 1, true), line)
  vim.o.columns = 40
  assert(#m.notice() < 80 and m.notice():find('c0dorna/hyper.nvim', 1, true), 'shortest wording')
end)

case('a failing vim.notify raises nothing and still records', function()
  local m = moved()
  vim.notify = function() error('broken notifier') end
  local errors = {}
  local schedule = vim.schedule
  vim.schedule = function(fn)
    schedule(function()
      local ok, err = pcall(fn)
      if not ok then table.insert(errors, err) end
    end)
  end
  m.warn_once()
  vim.wait(30, function() return false end)
  vim.schedule = schedule
  eq({}, errors, 'errors')
  assert(vim.uv.fs_stat(m.record_path()), 'recorded')
end)

case('works without vim.uv (Neovim 0.9)', function(got)
  local uv = vim.uv
  vim.uv = nil
  local ok, err = pcall(function() moved().warn_once() end)
  vim.uv = uv
  assert(ok, tostring(err))
  vim.wait(30, function() return false end)
  eq(1, #got.notes, 'shown')
end)

os.exit(failed == 0 and 0 or 1)
