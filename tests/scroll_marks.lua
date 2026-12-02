-- Run with: make test
-- A scrollbar mark on the background of the row it sits on (lua/nimblevim/ui/scroll_marks.lua)
-- under nvim --clean: a float built the way nvim-scrollbar builds it (empty lines, each row an
-- overlay of its text and groups), over the last column of a window with the current line's band
-- and diff lines. Read from the float's own grid, as the float draws it before it is laid over the
-- window.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

vim.o.lines, vim.o.columns = 30, 80
vim.cmd.colorscheme("nimble")
local function hex(name, key)
  local v = vim.api.nvim_get_hl(0, { name = name, link = false })[key]
  return v and ("#%06x"):format(v)
end
vim.api.nvim_set_hl(0, "MarkTest", { fg = "#8fd694" })
vim.api.nvim_set_hl(0, "MarkThumb", { bg = "#2a3a52" })
require("nimblevim.ui.scroll_marks").setup()

local lines = {}
for i = 1, 12 do
  lines[i] = "line " .. i
end
local src = vim.api.nvim_get_current_win()
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
vim.wo[src].cursorline = true
vim.api.nvim_win_set_cursor(src, { 3, 0 })

-- rows: 0-based row -> { text, groups }
local fbuf = vim.api.nvim_create_buf(false, true)
vim.bo[fbuf].filetype = "scrollbar"
local height = vim.api.nvim_win_get_height(src)
local empty = {}
for i = 1, height do
  empty[i] = ""
end
vim.api.nvim_buf_set_lines(fbuf, 0, -1, false, empty)
local bar = vim.api.nvim_open_win(fbuf, false, {
  relative = "win",
  win = src,
  anchor = "NE",
  row = 0,
  col = vim.api.nvim_win_get_width(src),
  width = 1,
  height = height,
  style = "minimal",
  focusable = false,
})
vim.wo[bar].winblend = 1
local pns = vim.api.nvim_create_namespace("scroll_marks_test")
local function rows(spec)
  vim.api.nvim_buf_clear_namespace(fbuf, pns, 0, -1)
  for row = 0, height - 1 do
    local r = spec[row] or { " ", "Normal" }
    vim.api.nvim_buf_set_extmark(fbuf, pns, row, 0, {
      id = row + 1,
      virt_text = { r },
      virt_text_pos = "overlay",
      hl_mode = "replace",
    })
  end
end

local function grid()
  for g = 2, 50 do
    if pcall(vim.api.nvim__inspect_cell, g, 0, 0) and vim.api.nvim__inspect_cell(g, 2, 0)[1] == "─" then
      return g
    end
  end
end
local function cell(row)
  vim.cmd.redraw()
  local c = vim.api.nvim__inspect_cell(grid(), row, 0)
  return {
    char = c[1],
    fg = c[2].foreground and ("#%06x"):format(c[2].foreground),
    bg = c[2].background and ("#%06x"):format(c[2].background),
  }
end

rows({ [2] = { "─", { "MarkTest" } }, [5] = { "─", { "MarkTest" } } })
vim.cmd.redraw()
check("the float has a grid of its own", grid() ~= nil)
local band, normal = hex("CursorLine", "bg"), hex("Normal", "bg")
local c = cell(2)
check("a mark on the current line is on the band", c.bg == band, vim.inspect(c))
check("in its own colour and glyph", c.fg == "#8fd694" and c.char == "─", vim.inspect(c))
c = cell(5)
check("a mark on another line is on the editor's background", c.bg == normal and c.fg == "#8fd694", vim.inspect(c))
vim.api.nvim_win_set_cursor(src, { 8, 0 })
c = cell(7)
check("an empty cell on the band is left as it is", c.bg ~= band and c.char == " ", vim.inspect(c))

vim.api.nvim_win_set_cursor(src, { 6, 0 })
c = cell(5)
check("the cursor moved: the band comes with it, in the next redraw", c.bg == band, vim.inspect(c))
c = cell(2)
check("and leaves the mark it left", c.bg == normal, vim.inspect(c))

rows({ [2] = { "─", { "MarkThumb", "MarkTest" } }, [5] = { "─", { "MarkThumb", "MarkTest" } } })
c = cell(5)
check("a mark on the thumb keeps the thumb's background", c.bg == "#2a3a52" and c.fg == "#8fd694", vim.inspect(c))

vim.wo[src].cursorline = false
rows({ [2] = { "─", { "MarkTest" } }, [5] = { "─", { "MarkTest" } } })
c = cell(5)
check("no band: the editor's background", c.bg == normal, vim.inspect(c))

-- A diff: line 3 changed, a line added after line 6.
local other = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, { split = "left", win = src })
local old = vim.deepcopy(lines)
old[3] = "line three"
table.remove(old, 7)
vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(other), 0, -1, false, old)
vim.api.nvim_win_call(other, vim.cmd.diffthis)
vim.api.nvim_win_call(src, vim.cmd.diffthis)
vim.wo[src].foldenable = false
vim.cmd.redraw()
vim.api.nvim_win_set_config(bar, {
  relative = "win",
  win = src,
  anchor = "NE",
  row = 0,
  col = vim.api.nvim_win_get_width(src),
})
local function row_of(lnum)
  vim.cmd.redraw()
  return vim.fn.screenpos(src, lnum, 1).row - 1 - vim.api.nvim_win_get_position(bar)[1]
end
local changed, added = row_of(3), row_of(7)
rows({ [changed] = { "─", { "MarkTest" } }, [added] = { "─", { "MarkTest" } }, [2] = { "─", { "MarkTest" } } })
c = cell(changed)
check("a mark on a changed line is on its colour", c.bg == hex("DiffChange", "bg"), vim.inspect(c))
c = cell(added)
check("a mark on an added line is on its colour", c.bg == hex("DiffAdd", "bg"), vim.inspect(c))
check("in its own colour", c.fg == "#8fd694" and c.char == "─", vim.inspect(c))
