-- The gutter, the current line band, splits, Visual mode and search matches in a real Nimble Vim at
-- 150 x 42, as the Edit, Split, SelectVisual and Search drawings show them.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

vim.o.columns, vim.o.lines = 150, 42
local p = require("nimblevim.theme.palette")
local dir = vim.fn.stdpath("cache") .. "/gutter"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local lines = {}
for i = 1, 40 do
  lines[i] = i % 10 == 4 and ("    $this->lines[] = " .. i .. ";") or ("    line " .. i)
end
local file = dir .. "/sample.php"
vim.fn.writefile(lines, file)
local other = dir .. "/other.txt"
vim.fn.writefile({ "one", "two", "three", "four", "five" }, other)
local buf = t.edit(file)
vim.api.nvim_win_set_cursor(0, { 26, 4 })
vim.cmd.redraw()

-- The gutter: 10 cells, the number right-aligned in 6, a space, the change mark, 2 spaces. Off the
-- band it is on a shade of its own (the "tint" look of ui/gutter.lua, the default).
local gutter = require("nimblevim.ui.gutter")
t.check("the tint by default", gutter.look == "tint", gutter.look)
local main = vim.api.nvim_get_current_win()
t.check("no sign column", vim.wo.signcolumn == "no", vim.wo.signcolumn)
t.check("the code starts at cell 11", vim.fn.getwininfo(main)[1].textoff == 10, vim.fn.getwininfo(main)[1].textoff)
local above, cur, below = t.gutter(1), t.gutter(26), t.gutter(27)
t.check("relative numbers above", above.text == "    25    ", ("%q"):format(above.text))
t.check("and below", below.text == "     1    ", ("%q"):format(below.text))
t.check("the cursor line shows its own number", cur.text == "    26    ", ("%q"):format(cur.text))
t.check("numbers in the gutter colour", t.hex(above.at(5)) == p.gutter, above.at(5))

vim.cmd.redraw()
local info = vim.fn.getwininfo(main)[1]
local row = info.winrow - 1 + info.winbar + 26 - info.topline
local leaf = t.cell(row, 5)
t.check("leaf number on the band", leaf.char == "6" and leaf.fg == p.leaf and leaf.bg == p.band and leaf.bold, vim.inspect(leaf))
for _, col in ipairs({ 0, 6, 7, 9, 10, 40 }) do
  local c = t.cell(row, col)
  t.check("the band over cell " .. (col + 1) .. " of the cursor row", c.bg == p.band, vim.inspect(c))
end
t.check(
  "no band on the next row: the gutter's shade",
  t.cell(row + 1, 0).bg == p.gutter_bg,
  vim.inspect(t.cell(row + 1, 0))
)
t.check("and the editor colour after it", t.cell(row + 1, 10).bg == p.bg, vim.inspect(t.cell(row + 1, 10)))

-- Splits: a blank band of the bar colour, 74 + 1 + 75 cells; in the other window no band and a
-- plain number on its cursor line.
vim.cmd("vsplit " .. vim.fn.fnameescape(other))
local right = vim.api.nvim_get_current_win()
vim.api.nvim_win_set_cursor(right, { 3, 0 })
vim.cmd("wincmd h")
vim.cmd.redraw()
t.check("back in the first window", vim.api.nvim_get_current_win() == main)
t.check(
  "widths as drawn",
  vim.api.nvim_win_get_width(main) == 74 and vim.api.nvim_win_get_width(right) == 75,
  vim.api.nvim_win_get_width(main) .. " " .. vim.api.nvim_win_get_width(right)
)
t.check("a blank separator", vim.opt.fillchars:get().vert == " ")
t.check("in the bar colour", t.hex("WinSeparator", "bg") == p.bg_deep and t.hex("WinSeparator") == p.bg_deep)
t.check("band in the current window", vim.wo[main].cursorline)
t.check("none in the other", not vim.wo[right].cursorline)
local plain = t.gutter(3, right)
t.check(
  "its cursor line number is plain",
  plain.text == "     3    " and plain.at(5) == gutter.hl("LineNr"),
  plain.text .. " " .. tostring(plain.at(5))
)
local rinfo = vim.fn.getwininfo(right)[1]
local rcell = t.cell(rinfo.winrow - 1 + rinfo.winbar + 3 - rinfo.topline, rinfo.wincol - 1 + 5)
t.check(
  "on the gutter's shade",
  rcell.char == "3" and rcell.fg == p.gutter and rcell.bg == p.gutter_bg,
  vim.inspect(rcell)
)

-- Past the end of a file Neovim draws no gutter: a float of its width (the filler) runs the shade
-- down to the window's last row, under every other float and taking no focus.
gutter.without_ui = true
local function filler_ok(win)
  local f = t.wait(2000, function()
    return gutter.filler(win) ~= nil
  end) and gutter.filler(win)
  if not f then
    return false, "no filler"
  end
  -- A float's place on the screen is worked out when the screen is drawn.
  vim.cmd.redraw()
  local info = vim.fn.getwininfo(win)[1]
  local fpos = vim.api.nvim_win_get_position(f)
  local fill = vim.api.nvim_win_call(win, vim.fn.winsaveview).topfill
  local cfg = vim.api.nvim_win_get_config(f)
  local first = info.winrow - 1 + info.winbar + fill + vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
  local ok = fpos[1] == first
    and fpos[2] == info.wincol - 1
    and vim.api.nvim_win_get_width(f) == 10
    and fpos[1] + vim.api.nvim_win_get_height(f) == info.winrow - 1 + info.winbar + info.height
    and not cfg.focusable
    and cfg.zindex == 1
  return ok, vim.inspect({ pos = fpos, first = first, info = info, cfg = cfg })
end
t.check("a filler past the end of the file", filler_ok(right))
local last = vim.fn.getwininfo(right)[1]
local past = t.cell(last.winrow - 1 + last.winbar + last.height - 1, last.wincol - 1 + 3)
t.check("on the gutter's shade to the last row", past.bg == p.gutter_bg, vim.inspect(past))
t.check("none for the file that fills its window", gutter.filler(main) == nil)
t.check(
  "the rows with no number (the row under the path row) on the shade too",
  gutter.blank() == "%#" .. gutter.hl("LineNr") .. "#" .. (" "):rep(10)
    and t.hex(gutter.hl("LineNr"), "bg") == p.gutter_bg,
  gutter.blank()
)
t.check("a wrapped row of the cursor line keeps the band", gutter.blank(true) == "", gutter.blank(true))

-- The line look: the gutter on the editor colour, a rule in the divider colour in its 9th cell, the
-- code where it was; down the filler too. Off: neither.
vim.cmd("NimbleGutter line")
local lined = t.gutter(1, right)
t.check(
  "line: the rule in the 9th cell",
  lined.text == "     2  │ " and lined.at(8) == "NimbleGutterEdge",
  ("%q"):format(lined.text)
)
t.check("in the divider colour", t.hex("NimbleGutterEdge") == p.rule, t.hex("NimbleGutterEdge"))
t.check("the numbers on the editor colour", lined.at(5) == "LineNrAbove", lined.at(5))
t.check("the code where it was", vim.fn.getwininfo(right)[1].textoff == 10)
t.check("line: the rows with no number", gutter.blank() == (" "):rep(8) .. "%#NimbleGutterEdge#│ ", gutter.blank())
t.check("line: a filler with the rule", filler_ok(right))
local fbuf = vim.api.nvim_win_get_buf(gutter.filler(right))
t.check(
  "its rows",
  vim.api.nvim_buf_get_lines(fbuf, 0, 1, false)[1] == (" "):rep(8) .. "│ "
    and vim.wo[gutter.filler(right)].winhighlight:find("Normal:NimbleGutterEdge", 1, true) ~= nil,
  vim.inspect(vim.api.nvim_buf_get_lines(fbuf, 0, 1, false))
)
vim.cmd("NimbleGutter off")
local bare = t.gutter(1, right)
t.check("off: as before", bare.text == "     2    " and bare.at(5) == "LineNrAbove", ("%q"):format(bare.text))
t.check("off: no filler", gutter.filler(right) == nil)
vim.cmd("NimbleGutter tint")
t.check("tint again: the filler back", filler_ok(right))
vim.cmd("wincmd l")
t.check("the band follows the cursor", vim.wo[right].cursorline and not vim.wo[main].cursorline)
vim.cmd("wincmd h")
vim.cmd("only")

-- Visual: the selection colour, and the band on the rest of the cursor row.
local band = require("nimblevim.ui.band")
vim.api.nvim_win_set_cursor(main, { 12, 0 })
t.check("no band of its own outside Visual mode", band.visual_row(main) == nil)
t.keys("Vjjj")
t.check("Visual mode", vim.api.nvim_get_mode().mode == "V", vim.api.nvim_get_mode().mode)
t.check("the band stays on the cursor row", band.visual_row(main) == 14, band.visual_row(main))
t.check("the selection colour", t.hex("Visual", "bg") == p.selection)
t.keys("<Esc>")
t.check("gone after Visual mode", band.visual_row(main) == nil)

-- Search: matches in the number colour on the selection colour, the current one dark on the number
-- colour, the count at the end of the line while the cursor is on a match, gone with the highlight.
local count = require("nimblevim.ui.search_count")
vim.api.nvim_win_set_cursor(main, { 10, 0 })
t.keys("/lines<CR>")
t.check(
  "the count at the end of the line",
  t.wait(3000, function()
    return count.text() == "2 of 4"
  end),
  count.text()
)
t.check("on the match line", vim.api.nvim_win_get_cursor(0)[1] == 14)
t.check("in the muted colour", t.hex("NimbleSearchCount") == p.muted, t.hex("NimbleSearchCount"))
t.check("matches amber on the selection colour", t.hex("Search") == p.number and t.hex("Search", "bg") == p.selection)
t.check("the current match", t.hex("CurSearch", "bg") == p.number and t.hex("CurSearch") == p.bg_deep)
t.keys("n")
t.check("n counts on", t.wait(3000, function()
  return count.text() == "3 of 4"
end), count.text())
t.keys("j")
t.check("off a match no count", count.text() == nil, count.text())
t.keys("k")
t.check("back on it", count.text() == "3 of 4", count.text())
t.keys("H")
t.check("H takes it away with the highlight", count.text() == nil, count.text())
t.keys("H")
t.check("and brings it back", count.text() == "3 of 4", count.text())
t.keys("<Esc>")
t.check("Esc clears it", count.text() == nil, count.text())
t.check("Neovim's own count is off", vim.o.shortmess:find("S", 1, true) ~= nil)

-- A problem, as the Edit drawing shows it: the icon in the gutter's first cell in its status
-- colour, and on the cursor's line its text two cells after the code, the icon first.
local icons = require("nimblevim.ui.icons")
local warn = icons.diagnostic("warn")
vim.diagnostic.set(vim.api.nvim_create_namespace("gutter_test"), buf, {
  { lnum = 26, col = 4, message = "Undefined property", severity = vim.diagnostic.severity.WARN },
})
vim.api.nvim_win_set_cursor(main, { 26, 4 })
vim.cmd.redraw()
local signed = t.gutter(27)
t.check("the warning's icon in the gutter", signed.text == warn.glyph .. "    1    ", ("%q"):format(signed.text))
info = vim.fn.getwininfo(main)[1]
row = info.winrow - 1 + info.winbar + vim.fn.winsaveview().topfill + 27 - info.topline
local sign = t.cell(row, 0)
t.check(
  "amber on the gutter's shade",
  sign.char == warn.glyph and sign.fg == p.number and sign.bg == p.gutter_bg,
  vim.inspect(sign)
)
local num = t.cell(row, 5)
t.check("the number in 4 cells after it", num.char == "1" and num.fg == p.gutter, vim.inspect(num))
local function line_text(lnum)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })) do
    if m[4].virt_text and m[4].virt_text_pos == "eol" then
      return m[4].virt_text
    end
  end
end
t.check("no text beside it while the cursor is elsewhere", line_text(27) == nil)
vim.api.nvim_win_set_cursor(main, { 27, 4 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
local vt = line_text(27)
t.check(
  "on the cursor's line: a blank, the icon, the text",
  vt and vt[1][1] == " " and vt[2][1] == warn.glyph and vt[3][1] == " Undefined property",
  vim.inspect(vt)
)
t.check(
  "the icon amber, the text at 0.7",
  vt and t.hex(vt[2][2]) == p.number and t.hex(vt[3][2]) == p.mix(p.number, p.bg, 0.7),
  vim.inspect(vt)
)
vim.api.nvim_buf_delete(buf, { force = true })
