-- The shared window helpers in a real Nimble Vim at 150 x 42, read back through the screen helpers
-- of e2e/helper.lua: a frame as FinderPadded draws it, a selected row, the bottom key row.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

vim.o.columns, vim.o.lines = 150, 42
local p = require("nimblevim.theme.palette")
local dir = vim.fn.stdpath("cache") .. "/ui"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local file = dir .. "/sample.lua"
vim.fn.writefile({ "local total = 0", "for i = 1, 3 do", "  total = total + i", "end", "return total" }, file)
t.edit(file)
vim.cmd.redraw()

local bar = t.bar()
t.check("the top bar reads", bar.text:find("sample.lua", 1, true) ~= nil, bar.text)
t.check("with a group per cell", bar.at(0) ~= nil, vim.inspect(bar))
local gutter = t.gutter(1)
t.check("the gutter of a line reads", gutter.text:find("1", 1, true) ~= nil, gutter.text)
t.check("a group's colour", t.hex("Normal", "bg") == p.bg, t.hex("Normal", "bg"))

-- A code cell: the first text cell of line 1, "local", in the keyword colour on the editor.
local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
local code = t.cell(info.winrow - 1 + info.winbar, info.wincol - 1 + info.textoff)
t.check("a code cell", code and code.char == "l" and code.bg ~= nil, vim.inspect(code))
local winbar = t.winbar()
t.check("a window bar reads", type(winbar.text) == "string")

local frame = require("nimblevim.ui.frame")
local f = frame.open({
  width = 122,
  height = 32,
  title = "Find files",
  count = "5 of 20",
  field = true,
  keys = { { "<CR>", "open" }, { "<Esc>", "close", right = true } },
  body = { "cart.ts", "CartService.php" },
})
require("nimblevim.ui.mark").set(f.buf, f.layout.body.row - f.layout.inner.row)
vim.cmd.redraw()

local corner = t.cell(5, 14)
t.check("the border's corner is blank", corner.char == " ", vim.inspect(corner))
t.check("on the dimmed editor", corner.bg == p.backdrop_dim, corner.bg)
local ok_border, bad_border = t.border(t.outer(f.win), p.border, p.backdrop_dim)
t.check("the border is a line against the fill, on the dimmed editor", ok_border, bad_border)
local title = t.cell(6, 17)
t.check("the title three cells in", title.char == "F" and title.fg == p.fg_bright and title.bold, vim.inspect(title))
t.check("on the window colour", title.bg == p.bg_raised, title.bg)
local count = t.cell(6, 132)
t.check("the count ends three cells before the edge", count.char == "0" and count.fg == p.muted, vim.inspect(count))
local field = t.cell(8, 17)
t.check("the field", field.bg == p.bg_deep, vim.inspect(field))
local sel = t.cell(10, 15)
t.check("the selected row's bar", sel.char == "▎" and sel.fg == p.leaf and sel.bg == p.selection, vim.inspect(sel))
local text = t.cell(10, 17)
t.check("its text bright and bold", text.char == "c" and text.fg == p.fg_bright and text.bold, vim.inspect(text))
local rule = t.cell(34, 20)
t.check("the rule", rule.char == "─" and rule.fg == p.rule, vim.inspect(rule))
local key = t.cell(35, 17)
t.check("a key", key.char == "e" and key.fg == p.type and key.bold, vim.inspect(key))
local label = t.cell(35, 23)
t.check("a label", label.char == "o" and label.fg == p.muted and not label.bold, vim.inspect(label))
local esc = t.cell(35, 124)
t.check("the right group", esc.char == "e" and esc.fg == p.type, vim.inspect(esc))
f:close()
t.check("closed together", not vim.api.nvim_win_is_valid(f.win) and not vim.api.nvim_win_is_valid(f.backdrop))

local sidebar = require("nimblevim.ui.sidebar")
sidebar.show("test", { title = "File tree", keys = { { "<CR>", "open" }, { "?", "all keys", right = true } } })
vim.cmd.redraw()
local row = t.cell(41, 3)
t.check("the key row's title", row.char == "F" and row.fg == p.fg_bright and row.bg == p.bg_deep, vim.inspect(row))
local help = t.cell(41, 146)
t.check("its right group ends three cells in", help.char == "s" and help.fg == p.muted, vim.inspect(help))
sidebar.hide("test")
t.check("and goes", sidebar.win() == nil)
