-- The small windows and the floating terminal in a real Nimble Vim at 150 x 42, read back cell by
-- cell: Rename (vim.ui.input), Code actions (vim.ui.select), a dialog over the panel, and the
-- terminal's frame and box. Default modules, nimble.json {}.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

vim.o.columns, vim.o.lines = 150, 42
local p = require("nimblevim.theme.palette")
local input = require("nimblevim.ui.input")
local pick = require("nimblevim.ui.pick")
local dir = vim.fn.stdpath("cache") .. "/dialogs"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local file = dir .. "/sample.txt"
vim.fn.writefile({ "one", "two", "three", "four", "five", "six", "seven", "eight", "subtotal" }, file)
t.edit(file)
vim.cmd.redraw()

t.check("vim.ui.input is Nimble's", vim.ui.input == input.input)
t.check("vim.ui.select is Nimble's", vim.ui.select == pick.select)

local function floats()
  return vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative ~= ""
  end, vim.api.nvim_list_wins())
end
local function frame_of(ft)
  for _, w in ipairs(floats()) do
    if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == ft then
      return w
    end
  end
end

local function backdrops()
  return #vim.tbl_filter(function(w)
    return vim.wo[w].winhighlight:find("NimbleBackdrop", 1, true) ~= nil
  end, floats())
end

-- Rename: 46 wide under the cursor's line, the title at the cursor's column.
vim.api.nvim_win_set_cursor(0, { 9, 0 })
local edit = vim.api.nvim_get_current_win()
local pos = vim.fn.screenpos(0, 9, 1)
local got = "unset"
vim.ui.input({ prompt = "New Name: ", default = "subtotal" }, function(text)
  got = text
end)
vim.cmd.redraw()
local fr = frame_of("nimbleinputframe")
t.check("the rename window opens", fr ~= nil)
local cfg = vim.api.nvim_win_get_config(fr)
local top, left = cfg.row, cfg.col
t.check("under the cursor's line", top == pos.row, ("%d vs %d"):format(top, pos.row))
local c = t.cell(top, left)
local box = t.outer(fr)
-- The rule over the key row joins the border, two rows above the bottom edge.
local ok_border, bad_border = t.border(box, p.border, p.bg, { box.row + box.height - 3 })
t.check("a square border on the dialog's fill", ok_border, bad_border)
local icons = require("nimblevim.ui.icons")
-- A title's icon: the role's glyph in its group, not bold, on the dialog's fill.
local function icon_cell(row, col, name)
  local role = icons.get(name)
  local ic = t.cell(row, col)
  return ic.char == role.glyph and ic.fg == t.hex(role.hl) and not ic.bold and ic.bg == p.bg, vim.inspect(ic)
end
t.check("the muted rename icon 3 cells in", icon_cell(top + 1, left + 3, "ui.rename"))
c = t.cell(top + 1, left + 5)
t.check(
  "Rename bold and bright after it",
  c.char == "R" and c.fg == p.fg_bright and c.bold and c.bg == p.bg,
  vim.inspect(c)
)
c = t.cell(top + 3, left + 3)
t.check("the field starts 3 cells in, deep", c.char == " " and c.bg == p.bg_deep, vim.inspect(c))
c = t.cell(top + 3, left + 5)
t.check("the name 5 cells in", c.char == "s" and c.fg == p.fg and c.bg == p.bg_deep, vim.inspect(c))
c = t.cell(top + 3, left + 42)
t.check("the field ends 3 cells from the edge", c.bg == p.bg_deep and t.cell(top + 3, left + 43).bg == p.bg)
c = t.cell(top + 5, left + 1)
t.check("the rule", c.char == "─" and c.fg == p.rule, vim.inspect(c))
c = t.cell(top + 6, left + 3)
t.check("enter in the key colour", c.char == "e" and c.fg == p.type and c.bold, vim.inspect(c))
c = t.cell(top + 6, left + 42)
t.check("esc cancel ends 3 cells from the edge", c.char == "l" and c.fg == p.muted, vim.inspect(c))
-- Typed keys run before the pending startinsert in a test: A stands in for it (the tmux capture
-- shows the field in Insert mode).
t.keys("A<C-w>name<CR>")
t.check(
  "enter renames",
  t.wait(1000, function()
    return got == "name"
  end),
  got
)
t.check("back in the file, in Normal mode", vim.api.nvim_get_current_win() == edit and vim.fn.mode() == "n")
t.check("the cursor where it was", vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 9, 0 }))

-- Code actions: 52 wide, numbered, the first row selected.
local items = { "Add PHPDoc", "Extract method", "Change visibility to protected", "Extract expression" }
local choice
vim.ui.select(items, { prompt = "Code actions:", kind = "codeaction" }, function(item)
  choice = item
end)
vim.cmd.redraw()
fr = frame_of("nimblepick")
cfg = vim.api.nvim_win_get_config(fr)
top, left = cfg.row, cfg.col
t.check("52 wide, 11 high", cfg.width == 50 and cfg.height == 9)
t.check("the muted code action icon 3 cells in", icon_cell(top + 1, left + 3, "ui.code_action"))
c = t.cell(top + 1, left + 5)
t.check("Code actions bold and bright after it", c.char == "C" and c.fg == p.fg_bright and c.bold, vim.inspect(c))
c = t.cell(top + 1, left + 48)
t.check("4 of 4 ends 3 cells from the edge, muted", c.char == "4" and c.fg == p.muted, vim.inspect(c))
c = t.cell(top + 3, left + 1)
t.check("the leaf bar on the selected row", c.char == "▎" and c.fg == p.leaf and c.bg == p.selection, vim.inspect(c))
c = t.cell(top + 3, left + 3)
t.check("its number in leaf", c.char == "1" and c.fg == p.leaf and c.bg == p.selection, vim.inspect(c))
c = t.cell(top + 3, left + 6)
t.check(
  "its text bright and bold",
  c.char == "A" and c.fg == p.fg_bright and c.bold and c.bg == p.selection,
  vim.inspect(c)
)
c = t.cell(top + 4, left + 3)
t.check("other numbers muted", c.char == "2" and c.fg == p.muted and c.bg == p.bg, vim.inspect(c))
c = t.cell(top + 4, left + 6)
t.check("other text plain", c.char == "E" and c.fg == p.fg and not c.bold, vim.inspect(c))
c = t.cell(top + 9, left + 18)
t.check("1-4 pick", c.char == "1" and c.fg == p.type, vim.inspect(c))
t.keys("3")
t.check(
  "3 applies the third",
  choice == items[3] and frame_of("nimblepick") == nil and backdrops() == 0,
  vim.inspect(choice)
)

-- A dialog from the panel goes over it and the panel stays.
vim.cmd("Nimble settings")
local panel = require("nimblevim.panel")
t.check("the panel opens", panel.is_open())
local pwin = vim.api.nvim_get_current_win()
got = "unset"
vim.ui.input({ prompt = "Tab width: ", default = "4" }, function(text)
  got = text
end)
vim.cmd.redraw()
t.check(
  "the panel stays under the dialog",
  t.wait(500, function()
    return panel.is_open() and frame_of("nimbleinputframe") ~= nil
  end)
)
fr = frame_of("nimbleinputframe")
t.check("above the panel, no backdrop", vim.api.nvim_win_get_config(fr).zindex > 50 and backdrops() == 0)
t.keys("<Esc>")
t.check(
  "esc goes back to the panel",
  t.wait(1000, function()
    return got == nil and vim.api.nvim_get_current_win() == pwin and panel.is_open()
  end)
)
panel.close()

-- The floating terminal as drawn: frame rows 5-36, cols 14-135; the deep box at rows 8-32, cols
-- 17-132; the shell from row 9, col 20; a blank row, the rule and Ctrl-/ hide.
vim.api.nvim_set_current_win(edit)
t.keys("<leader>/")
local term = require("nimblevim.util.terminal")
t.check(
  "space / opens it",
  t.wait(5000, function()
    return term.win() ~= nil
  end)
)
vim.cmd.redraw()
c = t.cell(5, 14)
t.check("the frame's corner", c.char == "┌" and c.fg == p.border, vim.inspect(c))
t.check("its border on its fill", t.border({ row = 5, col = 14, width = 122, height = 32 }, p.border, p.bg, { 34 }))
t.check("the muted terminal icon 3 cells in", icon_cell(6, 17, "ui.terminal"))
c = t.cell(6, 19)
t.check("Terminal bold and bright after it", c.char == "T" and c.fg == p.fg_bright and c.bold, vim.inspect(c))
c = t.cell(6, 132)
t.check("1 of 1 muted, 3 cells from the edge", c.char == "1" and c.fg == p.muted, vim.inspect(c))
t.check("the box's top row is deep", t.cell(8, 17).bg == p.bg_deep and t.cell(8, 132).bg == p.bg_deep)
t.check("with the frame either side", t.cell(8, 16).bg == p.bg and t.cell(8, 133).bg == p.bg)
c = t.cell(9, 20)
t.check("the shell starts 1 row and 3 cells in", c.win == term.win() and c.bg == p.bg_deep, vim.inspect(c))
t.check("its last row is 31", t.cell(31, 20).win == term.win() and t.cell(32, 20).win ~= term.win())
t.check("the box ends on row 32", t.cell(32, 17).bg == p.bg_deep and t.cell(33, 17).bg == p.bg)
c = t.cell(34, 15)
t.check("the rule", c.char == "─" and c.fg == p.rule, vim.inspect(c))
c = t.cell(35, 17)
t.check("Ctrl-/ hide", c.char == "C" and c.fg == p.type and t.cell(35, 24).char == "h", vim.inspect(c))
local buf = term.buf()
vim.cmd.stopinsert()
t.keys("<leader>/")
t.check("space / hides it, the shell kept", term.win() == nil and vim.api.nvim_buf_is_valid(buf))
vim.fn.jobstop(vim.b[buf].terminal_job_id)
