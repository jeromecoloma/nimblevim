-- Run with: make test
-- The selection band of a sidebar on the left carried over its separator column
-- (lua/nimblevim/ui/band_edge.lua) under nvim --clean: a one-cell float on the cursor row, in the
-- sidebar's band group, that follows the cursor, scrolling and resizing, and goes with the band.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

-- :winsize, not 'lines' and 'columns': under nvim -l those change the options and not the screen,
-- and the tabline of a second tab page is then drawn 150 cells wide on an 80-cell screen line,
-- past its end (a Neovim bug, which crashed this test now and then).
vim.cmd("winsize 150 42")
local edge = require("nimblevim.ui.band_edge")
local function settle()
  vim.cmd.redraw()
  vim.wait(100, function()
    return false
  end)
  vim.cmd.redraw()
end

local file = vim.api.nvim_get_current_win()
local side = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, { split = "left", win = -1, width = 39 })
local sbuf = vim.api.nvim_win_get_buf(side)
local rows = {}
for i = 1, 100 do
  rows[i] = "row " .. i
end
vim.api.nvim_buf_set_lines(sbuf, 0, -1, false, rows)
vim.wo[side].cursorline = true
vim.wo[side].winhighlight = "Normal:Pmenu,CursorLine:Visual"
vim.bo[sbuf].filetype = "nimbleside"
settle()
check("a window of a file type not added gets no cell", edge.cell(side) == nil)

edge.add("nimbleside")
settle()
local cell = edge.cell(side)
check("an added sidebar gets the cell", cell ~= nil)

local function at()
  local pos = vim.api.nvim_win_get_position(edge.cell(side))
  return pos[1], pos[2]
end
local function cursor_row()
  return vim.fn.screenpos(side, vim.api.nvim_win_get_cursor(side)[1], 1).row - 1
end
local row, col = at()
check("on the separator column, right of the sidebar's 39 cells", col == 39, col)
check("on the cursor row", row == cursor_row(), ("%d vs %d"):format(row, cursor_row()))
local c = vim.api.nvim_win_get_config(cell)
check("anchored to the cursor's line", c.relative == "win" and c.win == side and c.bufpos[1] == 0, vim.inspect(c))
check("one cell, under every other float", c.width == 1 and c.height == 1 and c.zindex == 1, vim.inspect(c))
check("takes no focus and no clicks", c.focusable == false and c.mouse == false, vim.inspect(c))
check(
  "in the sidebar's band group",
  vim.wo[cell].winhighlight == "Normal:Visual,NormalFloat:Visual",
  vim.wo[cell].winhighlight
)
check("the focus stays where it was", vim.api.nvim_get_current_win() == side)

vim.cmd("normal! 5j")
vim.api.nvim_exec_autocmds("CursorMoved", {})
check(
  "the cursor moved: the cell is on its line before the next redraw",
  vim.api.nvim_win_get_config(cell).bufpos[1] == 5,
  vim.inspect(vim.api.nvim_win_get_config(cell).bufpos)
)
settle()
row = at()
check("and on its row", row == cursor_row(), ("%d vs %d"):format(row, cursor_row()))
check("the same window moved, not a new one", edge.cell(side) == cell)

vim.api.nvim_set_current_win(file)
settle()
check("with the focus in the file, the cell stays", edge.cell(side) == cell)
vim.api.nvim_win_set_cursor(side, { 60, 0 })
settle()
row = at()
check("a cursor moved from outside: the cell follows", row == cursor_row(), ("%d vs %d"):format(row, cursor_row()))

vim.api.nvim_win_call(side, function()
  vim.fn.winrestview({ topline = 50 })
end)
vim.cmd.redraw()
row = at()
check("scrolled: the cell moves with the line in the same redraw", row == cursor_row(), ("%d vs %d"):format(row, cursor_row()))

vim.wo[side].signcolumn = "yes"
settle()
row, col = at()
check("with a sign column, still on the separator", col == 39, col)

vim.api.nvim_win_set_width(side, 44)
settle()
row, col = at()
check("the sidebar made wider: on its new separator", col == 44, col)
vim.api.nvim_win_set_width(side, 39)
vim.cmd("winsize 120 42")
settle()
row, col = at()
check("the screen made narrower: on the separator", col == 39 and row == cursor_row(), ("%d, %d"):format(row, col))
vim.cmd("winsize 150 42")
settle()

vim.api.nvim_set_current_win(file)
vim.cmd("topleft split")
local top = vim.api.nvim_get_current_win()
vim.api.nvim_exec_autocmds("WinResized", {})
settle()
row = at()
check("a window opened above the sidebar: the cell moves down with it", row == cursor_row(), ("%d vs %d"):format(row, cursor_row()))
vim.api.nvim_win_close(top, true)
vim.api.nvim_exec_autocmds("WinResized", {})
settle()
row = at()
check("and back up", row == cursor_row(), ("%d vs %d"):format(row, cursor_row()))

local seen = {}
for _ = 1, 4 do
  vim.cmd.wincmd("w")
  seen[#seen + 1] = vim.api.nvim_get_current_win()
end
check(
  "Ctrl-w w goes between the windows, never to the cell",
  not vim.tbl_contains(seen, edge.cell(side)) and vim.tbl_contains(seen, side) and vim.tbl_contains(seen, file),
  vim.inspect(seen)
)

vim.wo[side].cursorline = false
settle()
check("no band, no cell", edge.cell(side) == nil)
vim.wo[side].cursorline = true
vim.wo[side].cursorlineopt = "number"
settle()
check("a band on the number only, no cell", edge.cell(side) == nil)
vim.wo[side].cursorlineopt = "both"
settle()
check("the band back, the cell back", edge.cell(side) ~= nil)

vim.cmd.tabnew()
settle()
check("another tab page shown: no cell", edge.cell(side) == nil)
local floats = vim.tbl_filter(function(w)
  return vim.api.nvim_win_get_config(w).relative ~= ""
end, vim.api.nvim_tabpage_list_wins(0))
check("and none in that tab page", #floats == 0, #floats)
vim.cmd.tabprevious()
settle()
check("back: the cell is back", edge.cell(side) ~= nil)
vim.cmd("tabonly")

vim.api.nvim_win_close(file, true)
settle()
check("the sidebar alone, with no separator: no cell", edge.cell(side) == nil)
vim.cmd("vsplit")
vim.cmd.wincmd("L")
settle()
check("a window beside it again: the cell", edge.cell(side) ~= nil)

vim.api.nvim_win_close(side, true)
settle()
local left = vim.tbl_filter(function(w)
  return vim.api.nvim_win_get_config(w).relative ~= ""
end, vim.api.nvim_list_wins())
check("the sidebar closed: the cell goes", #left == 0, #left)
