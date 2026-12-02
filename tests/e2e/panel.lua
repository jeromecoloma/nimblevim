-- The panel in a real session, driven by typed keys. panel.json starts with the outline module off.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
vim.o.swapfile = false
local modules = require("nimblevim.modules")
local panel = require("nimblevim.panel")
local state = require("nimblevim.state")
local Config = require("lazy.core.config")
local icons = require("nimblevim.ui.icons")
local ON, OFF = icons.get("mark.on").glyph, icons.get("mark.off").glyph

local function find(pattern)
  for i, line in ipairs(panel.lines()) do
    if line:find(pattern) then
      return i, line
    end
  end
end
local function restart_state(id)
  return require("nimblevim.panel.restart").module_state(id)
end
local function message()
  return (panel.info() or {}).message or ""
end

local dir = vim.fn.stdpath("cache") .. "/panel"
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "notes" }, dir .. "/notes.txt")
local file_win = vim.api.nvim_get_current_win()
t.edit(dir .. "/notes.txt")

t.keys(",m")
t.check(",m opens the panel", panel.is_open() and panel.info().tab == "modules")
t.check("the panel is a float", vim.api.nvim_win_get_config(panel.info().win).relative == "editor")
t.check("outline is off at start", not modules.is_on("editor.outline") and Config.plugins["nimblevim-outline"] == nil)
local _, row = find("Outline sidebar")
t.check("its row reads off", row and row:match("^  " .. OFF .. " Outline sidebar%s+off$") ~= nil, row)
t.check(
  "at " .. vim.o.columns .. " columns the panel is one column",
  panel.info().narrow == (vim.o.columns < 120),
  vim.inspect({ vim.o.columns, panel.info().narrow })
)

t.keys("/outline<CR>")
t.check("typed / filters the rows", #panel.lines() == 2 and panel.info().query == "outline", vim.inspect(panel.lines()))
t.keys(" ")
t.check("Space switches it on", modules.is_on("editor.outline"))
t.check("live", message() == "Outline sidebar is on", message())
_, row = find("Outline sidebar")
t.check(
  "its row reads on, with its key count when narrow",
  row and row:match("^  " .. ON .. " Outline sidebar[%d keys]*$") and restart_state("editor.outline") == "on, live",
  row
)
if panel.info().narrow then
  t.keys("<CR>")
  t.check(
    "Enter opens its details under it",
    (panel.details()[1] or ""):find("^editor%.outline") ~= nil,
    vim.inspect(panel.details())
  )
  t.keys("<CR>")
  t.check("Enter again closes them", #panel.details() == 0, vim.inspect(panel.details()))
else
  t.check(
    "the details follow it",
    (panel.details()[1] or ""):find("^Outline sidebar") ~= nil,
    vim.inspect(panel.details())
  )
end
t.check("its setup is in lazy.nvim", Config.plugins["nimblevim-outline"] ~= nil)
t.check("its key is set", vim.fn.maparg(" o", "n") ~= "")

t.keys("2")
t.check("2 shows Keys", panel.info().tab == "keys")
t.keys("/space o<CR>")
local _, key = find("^    space o ")
t.check(
  "its key is active in the Keys tab",
  key and key:match("^    space o%s+Outline sidebar$") ~= nil,
  vim.inspect(panel.lines())
)

t.keys("1")
t.keys("/floating<CR>")
t.keys(" ")
t.check(
  "Space on an on module marks it off after restart",
  vim.deep_equal(state.read().off_after_restart, { "editor.terminal" }),
  vim.inspect(state.read())
)
_, row = find("Floating terminal")
t.check(
  "its row reads off after restart",
  row
    and row:match("^  " .. OFF .. " Floating terminal%s+restart$") ~= nil
    and restart_state("editor.terminal") == "off after restart",
  row
)
t.check("nothing is torn down", vim.fn.maparg(" /", "n") ~= "" and modules.running("editor.terminal"))
t.check(
  "the message says it, in the footer",
  message() == "Floating terminal is off after restart. quit and start again"
    and panel.footer():find("^Floating terminal is off after restart") ~= nil,
  panel.footer()
)
t.keys("gg")
local footer = panel.footer()
t.check(
  "the next key brings the keys back: 1 pending: quit and start again",
  footer:find("1 pending: quit and start again", 1, true) ~= nil and not footer:find("R restart", 1, true),
  footer
)
t.keys("R")
t.check("R outside nv says what to do", message():find("not started with nv", 1, true) ~= nil, message())

panel.filter("")
local all = #panel.lines()
-- What the panel shows each time the filter waits for the next key.
local typing, getcharstr = {}, vim.fn.getcharstr
vim.fn.getcharstr = function()
  typing[#typing + 1] = { query = panel.info().query, lines = panel.lines() }
  return getcharstr()
end
t.keys("/outl<Esc>")
vim.fn.getcharstr = getcharstr
local typed = typing[5] or {}
t.check(
  "the rows narrow while typing",
  typed.query == "outl" and #typed.lines == 2 and typed.lines[2]:find("Outline sidebar", 1, true),
  vim.inspect(typing)
)
t.keys("/<C-u>outz<BS><CR>")
t.check("Ctrl-u empties the filter, Backspace takes off a letter", panel.info().query == "out", panel.info().query)
t.keys("/<C-u>xyzzy<CR>")
t.check(
  "a filter that matches nothing says so",
  vim.deep_equal(panel.lines(), { '  Nothing matches "xyzzy"' }),
  vim.inspect(panel.lines())
)
t.keys("/<BS><BS><BS><BS><BS><CR>")
t.check("Backspace to empty shows every row", panel.info().query == "" and #panel.lines() == all, #panel.lines())
t.keys("/fug<Esc>")
t.check("Esc clears the typed filter", panel.info().query == "" and #panel.lines() == all, panel.info().query)

local before = table.concat(panel.lines(), "\n")
t.keys("xddupoAIOJ<C-r>")
t.check("editing keys change nothing", table.concat(panel.lines(), "\n") == before and panel.is_open())
t.check("and say the panel cannot be edited", message():find("cannot be edited", 1, true) ~= nil, message())
t.check("no Vim error", not vim.v.errmsg:find("E21", 1, true), vim.v.errmsg)

t.keys("q")
t.check("q closes", not panel.is_open())
t.check("back in the file", vim.api.nvim_get_current_win() == file_win)
t.keys(",k")
t.check(",k opens Keys", panel.is_open() and panel.info().tab == "keys")
t.keys("<Esc>")
t.check("Esc closes", not panel.is_open())
