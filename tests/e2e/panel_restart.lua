-- R in the panel saves the open files and exits with nv's restart code; the next start, with
-- NIMBLEVIM_RESUME=1, opens the same files, with their file types. cquit is caught here, and the
-- next start is a second nvim on the same root.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
vim.o.swapfile = false
local panel = require("nimblevim.panel")
local restart = require("nimblevim.panel.restart")

local dir = vim.fn.stdpath("cache") .. "/panel_restart"
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "local x = 1", "return x" }, dir .. "/beta.lua")
vim.fn.writefile({ "notes" }, dir .. "/my notes.txt")
t.edit(dir .. "/my notes.txt")
t.edit(dir .. "/beta.lua")
t.check("beta.lua is lua before", vim.bo.filetype == "lua", vim.bo.filetype)

local session = restart.session_path()
vim.fn.delete(session)
restart.set_code(75)
local cmd, quit = vim.cmd, nil
vim.cmd = setmetatable({}, {
  __index = cmd,
  __call = function(_, c, ...)
    if type(c) == "string" and c:match("^cquit") then
      quit = c
      return
    end
    return cmd(c, ...)
  end,
})
t.keys(",m")
t.keys("/floating<CR>")
t.keys(" ")
local footer = table.concat(vim.tbl_map(function(c)
  return c[1]
end, vim.api.nvim_win_get_config(panel.info().win).footer))
t.check(
  "started with nv, the footer offers R restart (1 pending)",
  footer:find("R restart (1 pending)", 1, true),
  footer
)
t.check(
  "and the message points at R",
  panel.info().message == "Floating terminal is off after restart. R restarts now",
  panel.info().message
)
t.keys("R")
vim.cmd = cmd
t.check("R exits with the restart code", quit == "cquit 75", quit)
t.check("the panel is closed", not panel.is_open())
t.check("the open files are saved", vim.fn.filereadable(session) == 1, session)

local probe = dir .. "/probe.lua"
local result = dir .. "/result.json"
vim.fn.delete(result)
vim.fn.writefile({
  "vim.wait(20000, function() return vim.fn.filereadable(" .. vim.inspect(session) .. ") == 0 end, 50)",
  "local bufs = {}",
  "for _, b in ipairs(vim.api.nvim_list_bufs()) do",
  "  if vim.bo[b].buflisted and vim.api.nvim_buf_get_name(b) ~= '' then",
  "    local loaded = vim.api.nvim_buf_is_loaded(b)",
  "    bufs[vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ':t')] = loaded and vim.bo[b].filetype or 'not loaded'",
  "  end",
  "end",
  "vim.fn.writefile({ vim.json.encode({",
  "  resuming = vim.g.nimblevim_resuming,",
  "  current = vim.fn.expand('%:t'),",
  "  bufs = bufs,",
  "  terminal = require('nimblevim.modules').running('editor.terminal'),",
  "  messages = vim.fn.execute('messages'),",
  "}) }, " .. vim.inspect(result) .. ")",
  "vim.cmd('qall!')",
}, probe)
local res = vim
  .system({
    "nvim",
    "--headless",
    "--cmd",
    "autocmd VimEnter * ++once lua vim.schedule(function() dofile(" .. vim.inspect(probe) .. ") end)",
  }, { env = { NIMBLEVIM_RESUME = "1" }, stdin = false })
  :wait(60000)
t.check("the next start exits", res.code == 0, res.code .. " " .. (res.stderr or ""))
local ok, got = pcall(function()
  return vim.json.decode(table.concat(vim.fn.readfile(result), "\n"))
end)
t.check("the next start reports its files", ok, got)
t.check("it knows it is resuming", got.resuming == true, vim.inspect(got))
t.check("the session file is used up", vim.fn.filereadable(session) == 0)
t.check("the current file comes back", got.current == "beta.lua", vim.inspect(got))
t.check("beta.lua is lua again", got.bufs["beta.lua"] == "lua", vim.inspect(got))
t.check("the file with a space in its name comes back", got.bufs["my notes.txt"] ~= nil, vim.inspect(got))
t.check("the module switched off is off", got.terminal == false, vim.inspect(got))
t.check("reopening the files prints no file info", not got.messages:find("%d+L, %d+B"), got.messages)
