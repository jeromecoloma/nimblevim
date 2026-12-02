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
t.check(
  "the message points at R",
  panel.info().message == "Floating terminal is off after restart. R restarts now",
  panel.info().message
)
t.keys("gg")
local footer = panel.footer()
t.check(
  "started with nv, the footer offers R restart (1 pending)",
  footer:find("R restart (1 pending)", 1, true),
  footer
)

-- A program still running in a terminal: R first opens the restart window over the panel, at 150 x
-- 42 read back cell by cell.
local columns, lines = vim.o.columns, vim.o.lines
vim.o.columns, vim.o.lines = 150, 42
local p = require("nimblevim.theme.palette")
local term = vim.api.nvim_create_buf(true, false)
local job
vim.api.nvim_buf_call(term, function()
  job = vim.fn.jobstart({ "sleep", "60" }, { term = true })
end)
local list = panel.info().win
t.keys("R")
local ask = restart.dialog()
t.check("R opens the restart window", ask and ask:valid() and panel.is_open() and quit == nil, quit)
vim.cmd.redraw()
local cfg = vim.api.nvim_win_get_config(ask.win)
local top, left = cfg.row, cfg.col
local warning = "sleep still running in a terminal: R again restarts and ends it"
t.check(
  "70 wide or as wide as its longest line, in the middle",
  cfg.width == math.max(restart.width - 2, 2 + #warning + 2 * 2)
    and left == math.floor((vim.o.columns - cfg.width - 2) / 2),
  vim.inspect(cfg)
)
local edge = cfg.width - 2
local c = t.cell(top, left)
t.check(
  "a square border on its fill",
  t.border(t.outer(ask.win), p.border, p.bg, ask.layout.rule and { ask.layout.rule.row }),
  vim.inspect(c)
)
c = t.cell(top + 1, left + 3)
t.check("the title's restart icon, muted", c.fg == t.hex("NimbleIconMuted"), vim.inspect(c))
c = t.cell(top + 1, left + 5)
t.check("Restart bold and bright", c.char == "R" and c.fg == p.fg_bright and c.bold and c.bg == p.bg)
c = t.cell(top + 1, left + edge)
t.check("1 pending ends 3 cells from the edge", c.char == "g" and c.fg == p.muted, vim.inspect(c))
local label = "Floating terminal: "
c = t.cell(top + 3, left + 3)
t.check("a pending change has the muted clock", c.fg == t.hex("NimbleIconMuted"), vim.inspect(c))
c = t.cell(top + 3, left + 5)
t.check("the pending change", c.char == "F" and c.fg == p.fg, vim.inspect(c))
c = t.cell(top + 3, left + 5 + #label)
t.check("its state in the value colour", c.char == "o" and c.fg == p.number, vim.inspect(c))
local warn = t.hex(require("nimblevim.ui.icons").get("diagnostic.warning").hl)
c = t.cell(top + 5, left + 3)
t.check("then the warning icon", c.fg == warn, vim.inspect(c))
c = t.cell(top + 5, left + 5)
t.check("and which program a restart ends, in its colour", c.char == "s" and c.fg == warn, vim.inspect(c))
c = t.cell(top + 7, left + 1)
t.check("the rule", c.char == "─" and c.fg == p.rule, vim.inspect(c))
c = t.cell(top + 8, left + 3)
t.check("R in the key colour", c.char == "R" and c.fg == p.type and c.bold, vim.inspect(c))
c = t.cell(top + 8, left + 5)
t.check("restart and end sleep", c.char == "r" and c.fg == p.muted, vim.inspect(c))
c = t.cell(top + 8, left + edge)
t.check("esc close ends 3 cells from the edge", c.char == "e" and c.fg == p.muted, vim.inspect(c))
t.keys("<Esc>")
t.check(
  "esc goes back to the panel",
  restart.dialog() == nil and panel.is_open() and vim.api.nvim_get_current_win() == list
)
vim.fn.jobstop(job)
vim.fn.jobwait({ job }, 1000)
vim.api.nvim_buf_delete(term, { force = true })
vim.o.columns, vim.o.lines = columns, lines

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
